-- Attach wires only to disposable replacement entities. If any edge cannot be made,
-- removing those entities rolls the new edges back; no original wire is disconnected.
local Wires = {}
local red, green = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
local player_origin = defines.wire_origin.player

local function external_edges(sources, single)
    local members = {}
    for _, source in ipairs(sources) do members[source.unit_number or source] = true end
    local edges, colors, networks, seen = {}, {}, {}, {}
    for _, source in ipairs(sources) do
        for id, connector in pairs(source.get_wire_connectors(false)) do
            -- Collection is read-only. Check each source connector, not each peer on it.
            local checked = false
            for _, connection in ipairs(connector.connections) do
                local target = connection.target
                if not (target and target.valid) then return end
                local owner = target.owner
                if not (owner and owner.valid) then return end
                if not members[owner.unit_number or owner] then
                    local origin = connection.origin or player_origin
                    if (id ~= red and id ~= green) or origin == defines.wire_origin.radars then return end
                    -- An identical link can appear on several sources; the connector API
                    -- distinguishes wire origins, even for the same pair of endpoints.
                    -- One merged connector cannot represent two independent
                    -- live networks of the same colour. Do not short them.
                    if not checked and #sources > 1 and source.type ~= 'entity-ghost' then
                        checked = true
                        local network = source.get_circuit_network(id)
                        if network and network.valid then
                            local number = network.network_id
                            if networks[id] and networks[id] ~= number then return nil, 'separate-networks' end
                            networks[id] = number
                        end
                    end
                    local endpoints = seen[id] or {}
                    seen[id] = endpoints
                    local origins = endpoints[target] or {}
                    endpoints[target] = origins
                    if not origins[origin] then
                        origins[origin] = true
                        edges[#edges + 1] = {id = id, origin = origin, target = target,
                            position = not single and owner.position or nil}
                    end
                    if not colors[id] or origin == player_origin then colors[id] = origin end
                end
            end
        end
    end
    return edges, colors
end

local function join(a, b, origin)
    if not a or not b then return false end
    return a.is_connected_to(b, origin) or a.connect_to(b, origin == player_origin, origin)
end

-- Targets are column-major. Keep the original rectangular internal network rather than
-- constructing connections via a bounding box that might contain unrelated entities.
local function link_grid(targets, height, id, origin)
    local nodes = {}
    for i, entity in ipairs(targets) do
        local node = entity.get_wire_connector(id, true)
        if not node then return end
        if i > height and not join(node, nodes[i - height], origin) then return end
        if (i - 1) % height ~= 0 and not join(node, nodes[i - 1], origin) then return end
        nodes[i] = node
    end
    return nodes
end

function Wires.attach(sources, targets, height)
    local single = #targets == 1
    local edges, colors = external_edges(sources, single)
    if not edges then return false, colors end
    if #edges == 0 then return true end
    local nodes = {}
    for id, origin in pairs(colors) do
        nodes[id] = link_grid(targets, height, id, origin)
        if not nodes[id] then return false end
    end
    local positions
    if not single then
        positions = {}
        for i, entity in ipairs(targets) do positions[i] = entity.position end
    end
    for _, edge in ipairs(edges) do
        if not edge.target.valid then return false end
        local candidates = nodes[edge.id]
        local closest
        if single then
            closest = candidates[1]
            if edge.origin == player_origin and not closest.can_wire_reach(edge.target) then return false end
        else
            local distance
            for i, p in ipairs(positions) do
                local node = candidates[i]
                local dx, dy = p.x - edge.position.x, p.y - edge.position.y
                local d = dx * dx + dy * dy
                if (not distance or d < distance) and (edge.origin ~= player_origin or node.can_wire_reach(edge.target)) then
                    closest, distance = node, d
                end
            end
        end
        if not join(closest, edge.target, edge.origin) then return false end
    end
    return true
end

return Wires
