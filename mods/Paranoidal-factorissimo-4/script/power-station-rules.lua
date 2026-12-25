-- Construction-only graph arithmetic. Capacities are units/second of a single fluid.
local M = {}
local limits = {{10, 15, 20}, {24, 36, 48}, {40, 60, 80}, {90, 135, 180}}
local sizes = {30, 46, 60, 90}
local tolerance = {0.10, 0.05, 0.02}
local reserve = {30, 60, 120}
local surplus = {1.05, 1.10, 1.15}
local cleaning = {0.25, 0.50, 1}
local EPS = 0.000001

local function max_flow(nodes, edges, sources, sinks, component_nodes)
    local graph = {}
    local start, finish = nodes + 1, nodes + 2
    -- Keep snapshot-wide node IDs, but allocate lists only for the component being solved.
    if component_nodes and #component_nodes < nodes then
        for _, node in ipairs(component_nodes) do graph[node] = {} end
        graph[start], graph[finish] = {}, {}
    else
        for i = 1, nodes + 2 do graph[i] = {} end
    end
    local function add(a, b, cap)
        local forward, backward = {to = b, cap = cap}, {to = a, cap = 0}
        forward.reverse, backward.reverse = backward, forward
        graph[a][#graph[a] + 1], graph[b][#graph[b] + 1] = forward, backward
    end
    local total = 0
    for _, source in ipairs(sources) do add(start, source.node, source.rate); total = total + source.rate end
    for _, sink in ipairs(sinks) do add(sink.node, finish, sink.rate) end
    for _, edge in ipairs(edges) do add(edge[1], edge[2], total) end
    local result = 0
    while true do
        local queue, level = {start}, {[start] = 0}
        for _, v in ipairs(queue) do
            for _, edge in ipairs(graph[v]) do
                if edge.cap > EPS and level[edge.to] == nil then
                    level[edge.to] = level[v] + 1
                    queue[#queue + 1] = edge.to
                end
            end
        end
        if not level[finish] then return result end
        local cursor = {}
        local function send(v, available)
            if v == finish then return available end
            local list = graph[v]
            for i = cursor[v] or 1, #list do
                cursor[v] = i
                local edge = list[i]
                if edge.cap > EPS and level[edge.to] == level[v] + 1 then
                    local amount = send(edge.to, math.min(available, edge.cap))
                    if amount > EPS then
                        edge.cap = edge.cap - amount
                        edge.reverse.cap = edge.reverse.cap + amount
                        return amount
                    end
                end
            end
            cursor[v] = #list + 1
            return 0
        end
        while true do
            local amount = send(start, total)
            if amount <= EPS then break end
            result = result + amount
        end
    end
end
M.max_flow = max_flow

local function walk(graph, queue, tail, seen, stamp, counts)
    local head = 1
    while head <= tail do
        local node = queue[head]
        if counts then counts[node] = (counts[node] or 0) + 1 end
        for _, target in ipairs(graph[node]) do
            if seen[target] ~= stamp then
                seen[target] = stamp
                tail = tail + 1
                queue[tail] = target
            end
        end
        head = head + 1
    end
end

local function reachable_from_any(graph, terminals)
    local seen, queue = {}, {}
    for _, terminal in ipairs(terminals) do
        local node = terminal.node
        if not seen[node] then seen[node] = 1; queue[#queue + 1] = node end
    end
    walk(graph, queue, #queue, seen, 1)
    return seen
end

local function reach_counts(graph, terminals)
    if #terminals == 1 then return reachable_from_any(graph, terminals) end
    local counts, seen, queue = {}, {}, {}
    for stamp, terminal in ipairs(terminals) do
        local node = terminal.node
        seen[node], queue[1] = stamp, node
        walk(graph, queue, 1, seen, stamp, counts)
    end
    return counts
end

local function station_reachability(c, adjacency, reverse, generators)
    local supply, demand, flow = c.supply, c.demand, c.flow
    local sources, sinks = c.sources, c.sinks
    -- If even tier I is impossible, only the generators' any-source reachability matters.
    local sustained = #sources >= 2 and supply + EPS >= demand * surplus[1] and flow + EPS >= demand
    local buffered = (#c.tanks > 0 or demand * reserve[1] <= EPS)
        and math.abs(supply - demand) / math.max(supply, demand) <= 0.10 + EPS
        and flow + EPS >= math.min(supply, demand) * 0.90
    local need_common = demand <= EPS or sustained or buffered
    local counts = need_common and reach_counts(adjacency, sources) or reachable_from_any(adjacency, sources)
    for _, sink in ipairs(sinks) do
        if counts[sink.node] and sink.entity and not sink.auxiliary then generators[#generators + 1] = sink.entity end
    end
    c.collector, c.capacity = false, 0
    if not need_common then return end
    local back_counts = reach_counts(reverse, sinks)
    for _, node in ipairs(c.nodes) do
        if counts[node] == #sources and back_counts[node] == #sinks then c.collector = true; break end
    end
    for _, tank in ipairs(c.tanks) do
        if counts[tank.node] == #sources and back_counts[tank.node] == #sinks then
            c.capacity = c.capacity + tank.capacity
        end
    end
end

-- A weakly connected shaft may contain one-way pumps. Share a balance only
-- between engines that can feed exactly the same set of consumers.
local function routes(result, c, adjacency)
    local groups, seen, queue = {}, {}, {}
    for stamp, source in ipairs(c.sources) do
        if not c.collector then
            seen[source.node], queue[1] = stamp, source.node
            walk(adjacency, queue, 1, seen, stamp)
        end
        local ids, outlets = {}, {}
        for _, sink in ipairs(c.sinks) do
            if c.collector or seen[sink.node] == stamp then
                local id = sink.entity.unit_number
                ids[#ids + 1], outlets[#outlets + 1] = id, sink
                if sink.auxiliary then result.cleaners[id] = true end
            end
        end
        if #ids > 0 then
            table.sort(ids)
            local key = table.concat(ids, ":")
            local group = groups[key]
            if not group then
                group = {key = key, sources = {}, sinks = outlets, flow = 0}
                groups[key] = group
                result.circuits[#result.circuits + 1] = group
            end
            group.sources[#group.sources + 1] = source
            group.flow = group.flow + source.rate
        end
        if c.collector then
            -- Shared manifold: no per-source traversal or repeated outlet arrays.
            local group = result.circuits[#result.circuits]
            group.sources, group.flow = c.sources, c.flow
            break
        end
    end
end

local function thresholds(size)
    for i, known in ipairs(sizes) do if size == known then return limits[i] end end
    local area = size * size / 900
    return {math.ceil(10 * area), math.ceil(15 * area), math.ceil(20 * area)}
end

-- Uniform-temperature components are deliberately conservative: do not invent a mixing model.
-- The graph result needs no live filter state. Return the ceiling for a separate ecology check.
function M.evaluate_graph(snapshot, size)
    local result = {fuel = 0, power = 0, blocks = 0, generators = {}}
    if snapshot.disqualified or #snapshot.sources == 0 or #snapshot.sinks == 0 then return result, 0 end
    local n, adjacency, reverse = snapshot.nodes, {}, {}
    for i = 1, n do adjacency[i], reverse[i] = {}, {} end
    for _, edge in ipairs(snapshot.edges) do
        local a, b = edge[1], edge[2]
        adjacency[a][#adjacency[a] + 1], reverse[b][#reverse[b] + 1] = b, a
    end
    local components, owner = {}, {}
    for i = 1, n do
        if not owner[i] then
            local c = {sources = {}, sinks = {}, tanks = {}, nodes = {i}}
            components[#components + 1] = c
            owner[i] = c
            for _, node in ipairs(c.nodes) do
                for _, target in ipairs(adjacency[node]) do
                    if not owner[target] then owner[target] = c; c.nodes[#c.nodes + 1] = target end
                end
                for _, target in ipairs(reverse[node]) do
                    if not owner[target] then owner[target] = c; c.nodes[#c.nodes + 1] = target end
                end
            end
        end
    end
    if #components == 1 then
        components[1].edges = snapshot.edges
    else
        for _, c in ipairs(components) do c.edges = {} end
        for _, edge in ipairs(snapshot.edges) do
            local edges = owner[edge[1]].edges -- both ends belong to the same weak component
            edges[#edges + 1] = edge
        end
    end
    for _, source in ipairs(snapshot.sources) do
        local c = owner[source.node]; c.sources[#c.sources + 1] = source
    end
    for _, sink in ipairs(snapshot.sinks) do
        local c = owner[sink.node]; c.sinks[#c.sinks + 1] = sink
    end
    for _, tank in ipairs(snapshot.tanks) do
        local c = owner[tank.node]; c.tanks[#c.tanks + 1] = tank
    end
    if snapshot.mechanical then
        -- Even a closed pump is not proof of local provenance. Reject a connected
        -- external shaft in either direction, never an unrelated cooling-water port.
        result.circuits, result.cleaners = {}, {}
        for _, node in ipairs(snapshot.boundaries) do
            local c = owner[node]
            if #c.sources > 0 or #c.sinks > 0 then result.reason = "external"; return result, 0 end
        end
    end
    local threshold, rated, components_used = thresholds(size), 0, {}
    local total_supply, total_demand, waste = 0, 0, 0
    for _, c in ipairs(components) do
        local temperature, same = nil, true
        for _, source in ipairs(c.sources) do
            if temperature and math.abs(temperature - source.temperature) > EPS then same = false end
            temperature = source.temperature
        end
        if same and temperature and #c.sinks > 0 then
            local compatible, dynamos = {}, {}
            local supply, demand, loss = 0, 0, 0
            for _, source in ipairs(c.sources) do supply = supply + source.rate end
            for _, sink in ipairs(c.sinks) do
                if temperature >= sink.minimum and temperature <= sink.maximum then
                    compatible[#compatible + 1] = sink
                    if not sink.auxiliary then dynamos[#dynamos + 1] = sink end
                    demand = demand + sink.rate
                    local fraction = math.min(1, (sink.useful_temperature - sink.default_temperature)
                        / (temperature - sink.default_temperature))
                    loss = loss + sink.rate * (1 - math.max(0, fraction))
                end
            end
            local flow = #compatible > 0 and max_flow(n, c.edges, c.sources, compatible, c.nodes) or 0
            if flow > EPS then
                c.sinks, c.supply, c.demand, c.flow = compatible, supply, demand, flow
                station_reachability(c, adjacency, reverse, result.generators)
                if result.circuits then
                    routes(result, c, adjacency)
                    -- Scrubbers count towards load and reserve, never towards generating blocks.
                    local generation = #dynamos == #compatible and flow or max_flow(n, c.edges, c.sources, dynamos, c.nodes)
                    local demand_mf, output = 0, 0
                    for _, sink in ipairs(dynamos) do
                        demand_mf = demand_mf + sink.rate
                        output = output + sink.rate * sink.model.joules / 60
                    end
                    local available = math.min(generation, math.max(0, flow - (demand - demand_mf)))
                    result.output = (result.output or 0) + output * available / math.max(EPS, demand_mf)
                    result.reserve = math.min(result.reserve or math.huge, c.capacity / demand)
                    flow = generation
                end
                components_used[#components_used + 1] = c
                total_supply, total_demand = total_supply + supply, total_demand + demand
                rated = rated + flow
                waste = waste + loss
            end
        end
    end
    -- One mechanical block is a medium set (8 MF/s), not 60 steam/s.
    result.blocks = rated / (snapshot.mechanical and 8 or 60)
    if snapshot.mechanical then
        result.supply, result.demand = total_supply, total_demand
        result.imbalance = math.abs(total_supply - total_demand) / math.max(EPS, total_supply, total_demand)
        if rated <= EPS then result.reason = "disconnected"; return result, 0 end
    end
    if total_demand <= EPS then return result, 0 end
    local ecology_limit = 0
    for tier = 1, 3 do
        if result.blocks + EPS >= threshold[tier] then
            ecology_limit = tier
            local imbalance = math.abs(total_supply - total_demand) / math.max(total_supply, total_demand)
            local bad, weight = 0, 0
            local all_power = true
            for _, c in ipairs(components_used) do
                local w = math.max(c.supply, c.demand)
                weight = weight + w
                if math.abs(c.supply - c.demand) / w > tolerance[tier] + EPS
                    or c.flow + EPS < math.min(c.supply, c.demand) * (1 - tolerance[tier]) then bad = bad + w end
                local sustained = c.collector and #c.sources >= 2 and c.supply + EPS >= c.demand * surplus[tier]
                    and c.flow + EPS >= c.demand
                local buffered = c.capacity + EPS >= c.demand * reserve[tier]
                    and math.abs(c.supply - c.demand) / w <= 0.10 + EPS
                    and c.flow + EPS >= math.min(c.supply, c.demand) * 0.90
                if not (sustained or buffered) then all_power = false end
            end
            if imbalance <= tolerance[tier] + EPS and (tier == 1 or bad <= weight * (tier == 2 and 0.05 or 0.02) + EPS)
                and (tier < 3 or waste <= total_demand * 0.01 + EPS) then result.fuel = tier end
            if all_power and #components_used > 0 then result.power = tier end
        end
    end
    if snapshot.mechanical then
        local target = math.min(result.fuel, result.power) + 1
        result.target = target
        result.seconds = reserve[math.min(3, target)]
        if target <= 3 then
            if ecology_limit < target then
                result.reason, result.need = "size", threshold[target] * 8
            elseif result.fuel < target then
                result.reason = result.imbalance > tolerance[target] + EPS and "balance" or "branch"
                result.need = tolerance[target] * 100
            else
                result.reason, result.need = "reserve", reserve[target]
            end
        end
    end
    return result, ecology_limit
end

function M.clean_target(tier, pollution, serviced)
    local next_tier = cleaning[tier + 1]
    if next_tier and serviced + EPS < pollution * next_tier then return next_tier * 100 end
end

function M.ecology_tier(limit, pollution, serviced)
    if limit > 0 and (pollution or 0) > EPS then
        local cleaned = (serviced or 0) + EPS
        for tier = limit, 1, -1 do
            if cleaned >= pollution * cleaning[tier] then return tier end
        end
    end
    return 0
end

function M.evaluate(snapshot, size)
    local result, limit = M.evaluate_graph(snapshot, size)
    result.ecology = M.ecology_tier(limit, snapshot.pollution, snapshot.cleaning)
    return result
end

return M
