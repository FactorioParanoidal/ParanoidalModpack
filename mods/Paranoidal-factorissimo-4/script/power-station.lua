local rules = require("script.power-station-rules")
local credit = require("script.power-station-credit")
local mf = require("script.mechanical-station")
local filters = require("script.power-station-filters")
local indicators = require("script.specialization-indicators")
local inspection = require("script.specialization-inspection")
local M = {}
local ENERGY = "factory-specialization-power-energy"
local TECH = "factory-specialization-optimization"
local blocked = {furnace = true, lab = true, ["mining-drill"] = true, reactor = true,
    ["fusion-reactor"] = true, ["fusion-generator"] = true, ["burner-generator"] = true,
    ["solar-panel"] = true, ["rocket-silo"] = true}
local models, graph_cache = {}, {}
local EMPTY = {}

local function allowed(factory)
    local b, f, s = factory.building, factory.force, factory.inside_surface
    if not (factory.built and not factory.inactive and factory.layout and b and b.valid and f and f.valid) then return false end
    local building_force, force_index = b.force_index, f.index
    if building_force ~= force_index or not (s and s.valid) then return false end
    local tech = f.technologies[TECH]
    return tech and tech.researched, force_index
end

local function rated_pollution(entity, source)
    local p = entity.prototype
    local emissions = p.emissions_per_second.pollution or 0
    if source then
        emissions = emissions + (source.emissions_per_joule.pollution or 0)
            * p.get_max_energy_usage(entity.quality) * 60
    end
    return emissions * 60
end

local function air_filter(name)
    return mf.scrubber(name) or name:match("^CW%-air%-filter%-machine%-") or name:match("^angels%-air%-filter")
end

M.energy_converter = mf.converter
M.mechanical_engine = mf.engine
function M.workshop_blocker(entity)
    local kind = entity.type
    return kind == "furnace" or (kind == "assembling-machine" and not air_filter(entity.name) and not mf.engine(entity.name))
end

local function model(entity, name, t)
    local quality = entity.quality
    local key = name .. "\0" .. quality.name
    local cached = models[key]
    if cached ~= nil then return cached end
    local p = entity.prototype
    local info = false
    if t == "boiler" and p.boiler_mode == "output-to-separate-pipe" then
        local source = p.burner_prototype or p.fluid_energy_source_prototype
        local steam, water
        for i, box in ipairs(p.fluidbox_prototypes) do
            if box.filter and box.filter.name == "steam" then steam = i end
            if box.filter and box.filter.name == "water" then water = box.filter end
        end
        if source and steam and water and p.target_temperature and p.target_temperature > water.default_temperature then
            info = {kind = "boiler", box = steam, temperature = p.target_temperature,
                rate = p.get_max_energy_usage(quality) * 60
                    / ((p.target_temperature - water.default_temperature) * p.fluidbox_prototypes[steam].filter.heat_capacity),
                pollution = math.max(0, rated_pollution(entity, source))}
        end
    elseif t == "generator" and not p.burns_fluid then
        for i, box in ipairs(p.fluidbox_prototypes) do
            if box.filter and (box.filter.name == "steam" or box.filter.name == mf.fluid) then
                local mechanical = box.filter.name == mf.fluid
                info = {kind = "engine", box = i, mechanical = mechanical,
                    joules = mechanical and (150 - box.filter.default_temperature) * box.filter.heat_capacity * p.effectivity or nil,
                    rate = (p.get_fluid_usage_per_tick(quality) or 0) * 60,
                    minimum = p.minimum_input_temperature or box.filter.default_temperature,
                    maximum = p.maximum_input_temperature or math.huge,
                    useful_temperature = p.maximum_temperature, default_temperature = box.filter.default_temperature,
                    output = p.get_max_energy_production(quality)}
                break
            end
        end
    elseif t == "assembling-machine" and air_filter(name) then
        local source = p.electric_energy_source_prototype or p.burner_prototype or p.fluid_energy_source_prototype
        local receiver = p.effect_receiver
        info = {kind = "filter", cleaning = math.max(0, -rated_pollution(entity, source)),
            local_effects = receiver and receiver.uses_local_effects}
    end
    models[key] = info
    return info
end

local function filter_ready(entity)
    local recipe, quality = entity.get_recipe()
    if not recipe then return false end
    -- A loaded craft remains serviced, including the clean-air pause after consuming its last filter.
    if entity.is_crafting() then return true end
    if mf.scrubber(entity.name) then return mf.supplied(entity, recipe) end
    local inventory = entity.get_inventory(defines.inventory.crafter_input)
    for _, ingredient in ipairs(recipe.ingredients) do
        if ingredient.type == "item" and (not inventory
            or inventory.get_item_count {name = ingredient.name, quality = quality} < ingredient.amount) then return false end
        if ingredient.type == "fluid" then return false end
    end
    return true
end

local function kind_in_room(entity, left, right)
    if not entity.unit_number then return end
    local kind = entity.type
    if kind == "entity-ghost" then return end
    local p = entity.position
    if p.x >= left[1] and p.x < right[1] and p.y >= left[2] and p.y < right[2] then return kind end
end

-- nil: disqualifying equipment; false: ordinary equipment that is not a terminal or cleaner.
local function classify(entity, kind)
    if blocked[kind] then return nil end
    local name = entity.name
    if has_layout(name) or (kind == "electric-energy-interface" and entity.power_production > 0) then return nil end
    if kind == "assembling-machine" and mf.engine(name) then return mf.model(entity, rated_pollution) end
    if kind == "boiler" or kind == "generator" or kind == "assembling-machine" then return model(entity, name, kind) or nil end
    return false
end

local function copy_prefix(array, count)
    local copy = {}
    for i = 1, count do copy[i] = array[i] end
    return copy
end

local function snapshot(factory, area, previous, workshop_blocker)
    local surface, force = factory.inside_surface, factory.force
    local left, right = area[1], area[2]
    -- This witness came from the workshop's native query earlier in this callback.
    if workshop_blocker and workshop_blocker.valid and workshop_blocker.force == force and workshop_blocker.surface == surface
        and kind_in_room(workshop_blocker, left, right) and M.workshop_blocker(workshop_blocker) then
        return nil, workshop_blocker.name
    end
    if previous and previous.blocker then
        -- Confirm one blocker with the same native area/force query, not cached geometry or state.
        local candidate = surface.find_entities_filtered {area = area, force = force, name = previous.blocker, limit = 1}[1]
        local kind = candidate and kind_in_room(candidate, left, right)
        if kind and classify(candidate, kind) == nil then
            return nil, previous.blocker
        end
    end
    if not previous and surface.count_entities_filtered {area = area, force = force, type = "boiler", limit = 1} == 0
        and not mf.present(surface, area, force) then return end
    local entities = surface.find_entities_filtered {area = area, force = force}
    -- Keep the native query order for node IDs, ties and generator summation.
    local classified, boiler, engine = {}, false, false
    local mechanical, industrial = nil, true
    for index, entity in ipairs(entities) do
        local kind = kind_in_room(entity, left, right)
        if kind then
            local info = classify(entity, kind)
            if info == nil then return nil, entity.name end
            classified[index] = info
            if info and info.kind ~= "filter" then
                local shaft = info.mechanical or false
                if mechanical ~= nil and mechanical ~= shaft then return nil, nil, "mixed" end
                mechanical = shaft
                industrial = industrial and (entity.name == mf.industrial or entity.name == mf.dynamo)
                boiler = boiler or info.kind == "boiler"
                engine = engine or (info.kind == "engine" and info.rate > 0)
            end
        end
    end
    if not (boiler and engine) then return nil, nil, mechanical and "incomplete" or nil end

    local result = {nodes = 0, sources = {}, sinks = {}, tanks = {}, filters = {}, pollution = 0, cleaning = 0,
        mechanical = mechanical, industrial = industrial, boundaries = {}, scrubbers = {}, industrial_count = 0}
    local fluid = mechanical and mf.fluid or "steam"
    local boxes, connections, fluid_entities = {}, {}, {}
    local old_sources = previous and previous.sources or EMPTY
    local old_sinks = previous and previous.sinks or EMPTY
    local old_tanks = previous and previous.tanks or EMPTY
    for index, entity in ipairs(entities) do
        local info = classified[index]
        if info ~= nil then
            local intake, demand, amount
            if info and info.kind == "filter" then
                if mf.scrubber(entity.name) then
                    if not mechanical then return nil, entity.name end
                    intake, demand, amount = mf.load(entity)
                    if intake and info.cleaning > 0 and info.local_effects and filter_ready(entity) then
                        result.scrubbers[#result.scrubbers + 1] = {entity = entity, cleaning = info.cleaning}
                    end
                elseif info.cleaning > 0 and info.local_effects and filter_ready(entity) then
                    result.cleaning = result.cleaning + info.cleaning -- Nominal, never the boosted effect.
                    result.filters[#result.filters + 1] = entity
                end
            elseif mechanical and info and (entity.name == mf.industrial or entity.name == mf.dynamo) then
                result.industrial_count = result.industrial_count + 1
            end
            local list, links, tank
            for i = 1, entity.fluids_count do
                local box = entity.get_fluid_box_prototype(i)
                if box and box.object_name == "LuaFluidBoxPrototype" and (not box.filter or box.filter.name == fluid)
                    and (not mechanical or not info or info.box == i or intake == i) then
                    if not list then
                        if entity.status == defines.entity_status.pipeline_overextended then break end
                        list, links = {}, {}
                        local unit = entity.unit_number
                        boxes[unit], connections[unit] = list, links
                        fluid_entities[#fluid_entities + 1] = entity
                        tank = entity.type == "storage-tank" and not entity.prototype.hidden
                    end
                    local node = result.nodes + 1
                    result.nodes, list[i] = node, node
                    links[i] = entity.get_fluid_box_pipe_connections(i) or EMPTY
                    if mechanical and mf.boundary(entity) then result.boundaries[#result.boundaries + 1] = node end
                    if tank then
                        local capacity, index = entity.get_fluid_capacity(i), #result.tanks + 1
                        local old = old_tanks[index]
                        result.tanks[index] = old and old.node == node and old.capacity == capacity and old
                            or {node = node, capacity = capacity}
                    end
                end
            end
            local node = list and info and list[intake or info.box]
            if node and intake and demand > 0 then
                local index = #result.sinks + 1
                local old = old_sinks[index]
                result.auxiliary_count = (result.auxiliary_count or 0) + 1
                result.sinks[index] = old and old.node == node and old.entity == entity and old.rate == demand
                    and old.amount == amount and old or {node = node, model = info, entity = entity, auxiliary = true,
                        amount = amount, rate = demand, minimum = 150, maximum = math.huge,
                        useful_temperature = 150, default_temperature = 10}
            elseif node and info.kind == "boiler" then
                local index = #result.sources + 1
                local old = old_sources[index]
                if mechanical and old and old.entity == entity and old.model.recipe == info.recipe
                    and old.rate == info.rate and old.model.amount == info.amount then info = old.model end
                result.sources[index] = old and old.node == node and old.model == info and old
                    or {node = node, model = info, rate = info.rate, temperature = info.temperature,
                        entity = mechanical and entity or nil}
                result.pollution = result.pollution + info.pollution
            elseif node and info.kind == "engine" and info.rate > 0 then
                local index = #result.sinks + 1
                local old = old_sinks[index]
                result.sinks[index] = old and old.node == node and old.model == info and old.entity == entity and old
                    or {node = node, model = info, entity = entity, rate = info.rate, minimum = info.minimum,
                        maximum = info.maximum, useful_temperature = info.useful_temperature, default_temperature = info.default_temperature}
                result.output = (result.output or 0) + info.output
            end
        end
    end
    if #result.sources == 0 or #result.sinks == 0 then return nil, nil, mechanical and "disconnected" or nil end

    -- Verify the edge stream in its original order, sharing it on a hit. Copy only at the first difference.
    local old_edges = previous and previous.edges or EMPTY
    local edges, count = nil, 0
    local function add_edge(a, b)
        count = count + 1
        if not edges then
            local old = old_edges[count]
            if old and old[1] == a and old[2] == b then return end
            edges = copy_prefix(old_edges, count - 1)
        end
        edges[count] = {a, b}
    end
    for _, entity in ipairs(fluid_entities) do
        local unit = entity.unit_number
        local list, links = boxes[unit], connections[unit]
        for i, node in pairs(list) do
            for _, link in ipairs(links[i]) do
                local target, index = link.target, link.target_fluidbox_index
                if mechanical and target and target.valid and not boxes[target.unit_number] then
                    result.boundaries[#result.boundaries + 1] = node
                end
                if target and target.valid and link.flow_direction ~= "input" then
                    local target_unit = target.unit_number
                    local other = boxes[target_unit]
                    if other and other[index] then
                        local back = connections[target_unit][index][link.target_pipe_connection_index or 0]
                        if back and back.flow_direction ~= "output" then add_edge(node, other[index]) end
                    end
                end
            end
        end
        if entity.type == "pump" then
            for i, input in pairs(list) do
                local a = entity.get_fluid_box_prototype(i)
                if a.production_type == "input" then
                    for j, output in pairs(list) do
                        if entity.get_fluid_box_prototype(j).production_type == "output" then add_edge(input, output) end
                    end
                end
            end
        end
    end
    result.edges = edges or (count == #old_edges and old_edges or copy_prefix(old_edges, count))
    return result
end

local function same_entries(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

local function evaluate(factory, sample, previous, blocker)
    local id = factory.id
    if not sample then
        if not blocker then graph_cache[id] = nil
        elseif not previous or previous.blocker ~= blocker then graph_cache[id] = {blocker = blocker} end
        return nil, 0
    end
    local size = factory.layout.inside_size
    if previous and previous.size == size and previous.nodes == sample.nodes and previous.edges == sample.edges
        and same_entries(previous.boundaries, sample.boundaries)
        and same_entries(previous.sources, sample.sources) and same_entries(previous.sinks, sample.sinks)
        and same_entries(previous.tanks, sample.tanks) then
        return previous.tiers, previous.ecology_limit
    end
    local tiers, ecology_limit = rules.evaluate_graph(sample, size)
    -- Derived and unsaved. Filter readiness, power used and effects are never read from this cache.
    graph_cache[id] = {size = size, nodes = sample.nodes, edges = sample.edges, sources = sample.sources,
        sinks = sample.sinks, tanks = sample.tanks, boundaries = sample.boundaries, tiers = tiers, ecology_limit = ecology_limit}
    return tiers, ecology_limit
end

local function update_panel(factory, state, inspection_follows)
    local specialization = factory.specialization
    if not specialization then return end
    local was_visible = not inspection_follows and inspection.has_station_panel(specialization)
    indicators.update_station(factory, specialization, state)
    -- A workshop refresh or teardown already updates its own viewers using the new state.
    if not inspection_follows and was_visible ~= inspection.has_station_panel(specialization) then
        inspection.station_panel_changed(factory)
    end
end

-- The links belong to the current enqueue only. Cancellation unlinks it in O(1),
-- leaving both refresh slots available to the next two live stations.
local function unlink(queue, id)
    local link = queue.links[id]
    if not link then return end
    if link.prev then queue.links[link.prev].next = link.next else queue.first = link.next end
    if link.next then queue.links[link.next].prev = link.prev else queue.last = link.prev end
    queue.links[id] = nil
end

function M.clear(factory, inspection_follows)
    graph_cache[factory.id] = nil
    filters.clear(factory)
    update_panel(factory, nil, inspection_follows)
    local state = factory.power_station
    if state and state.helper and state.helper.valid then state.helper.destroy() end
    factory.power_station = nil
    if storage.factory_station_active then storage.factory_station_active[factory.id] = nil end
    if storage.factory_station_dirty then storage.factory_station_dirty[factory.id] = nil end
    local queue = storage.factory_station_queue
    if queue and queue.links then unlink(queue, factory.id) end
end

-- A separate production sample also works below the first tier. Never poll a
-- room from the dispatcher or carry lifetime counts across recipe changes.
local function diagnostics(state, sample, tiers, reason, blocker)
    if not state.mechanical then
        state.production = nil
        return reason and {reason = reason, blocker = blocker} or nil
    end
    if not tiers.output then state.production = nil; return {reason = tiers.reason} end
    local old = state.production
    local counts, total, n = {}, 0, 0
    local same = old ~= nil
    for _, circuit in ipairs(tiers.circuits) do
        for _, row in ipairs(circuit.sources) do
            local id, count = row.entity.unit_number, row.entity.products_finished
            local prior = old and old.counts[id]
            if not prior or prior.recipe ~= row.model.recipe or prior.count > count then same = false
            else total = total + (count - prior.count) * row.model.amount end
            counts[id], n = {recipe = row.model.recipe, count = count}, n + 1
        end
    end
    local measured
    if same and old.n == n then
        if game.tick - old.tick < 60 then measured = old.rate; counts = nil
        else measured = total * 60 / (game.tick - old.tick) end
    end
    if counts then state.production = {tick = game.tick, n = n, counts = counts, rate = measured} end
    return {reason = tiers.reason, need = tiers.need, target = tiers.target, seconds = tiers.seconds,
        supply = tiers.supply, demand = tiers.demand, actual = measured, imbalance = tiers.imbalance,
        reserve = tiers.reserve, output = tiers.output, coverage = sample.pollution > 0 and sample.cleaning / sample.pollution or 0,
        industrial = sample.industrial_count, machines = #sample.sources + #sample.sinks - (sample.auxiliary_count or 0),
        clean_target = rules.clean_target(state.ecology, sample.pollution, sample.cleaning), blocks = tiers.blocks}
end

function M.refresh(factory, workshop_blocker, inspection_follows, area, has_engine)
    if not allowed(factory) then M.clear(factory, inspection_follows); return end
    area = area or factorissimo.factory_interior_area(factory)
    local previous = graph_cache[factory.id]
    local sample, blocker, reason = snapshot(factory, area, previous, workshop_blocker)
    local tiers, ecology_limit = evaluate(factory, sample, previous, blocker)
    if sample and sample.mechanical then
        for _, cleaner in ipairs(sample.scrubbers) do
            if tiers.cleaners[cleaner.entity.unit_number] then
                sample.cleaning = sample.cleaning + cleaner.cleaning
                sample.filters[#sample.filters + 1] = cleaner.entity
            end
        end
    elseif blocker and (has_engine or (has_engine == nil and mf.present(factory.inside_surface, area, factory.force))) then
        reason = mf.engine(blocker) and "recipe" or "blocker"
    end
    local state = factory.power_station or {}
    factory.power_station = state
    state.fuel, state.power = tiers and tiers.fuel or 0, tiers and tiers.power or 0
    state.ecology = sample and rules.ecology_tier(ecology_limit, sample.pollution, sample.cleaning) or 0
    if tiers then
        state.generators = tiers.generators
    elseif not state.generators or next(state.generators) then
        state.generators = {}
    end
    state.mechanical = sample and sample.mechanical or false
    state.premium = state.mechanical and sample.industrial and mf.premium(state.fuel, state.power) or false
    state.multiplier = credit.multiplier(state.fuel, state.power) * (1 + (state.premium or 0) / 100)
    state.diagnostics = diagnostics(state, sample, tiers, reason, blocker)
    if state.mechanical and state.multiplier > 1 then
        mf.bind(state, tiers.circuits, game.tick)
    else
        state.meters, state.prices, state.loads = nil, nil, nil
    end
    state.dirty = false
    -- Only the live credit and cleaner checks need persisted bounds between samples.
    state.bounds = (state.multiplier > 1 or state.ecology > 0) and area or nil
    state.capacity = math.max(1, (sample and sample.output or 0) * (state.multiplier - 1) * 2)
    if not state.last_output or state.multiplier <= 1 then state.last_output = 0 end
    if state.ecology > 0 or (state.filter_units and next(state.filter_units)) then
        filters.apply(factory, sample and sample.filters or EMPTY, filters.rate(state.ecology) * (state.mechanical and 10 or 1))
    end
    storage.factory_station_active = storage.factory_station_active or {}
    if state.multiplier > 1 then
        if not (state.helper and state.helper.valid and state.helper.force == factory.force) then
            if state.helper and state.helper.valid then state.helper.destroy() end
            local pole = factorissimo.get_or_create_inside_power_pole(factory)
            state.helper = pole and pole.valid and factory.inside_surface.create_entity {name = ENERGY, position = pole.position, force = factory.force} or nil
            if state.helper then
                state.helper.destructible = false
                state.helper.operable = false
                state.helper.energy = 0
                state.last_buffer = 0
                state.last_tick = game.tick
            end
        end
        if state.helper then
            state.helper.electric_buffer_size = state.capacity
            storage.factory_station_active[factory.id] = factory
        else
            storage.factory_station_active[factory.id] = nil
        end
    else
        if state.helper and state.helper.valid then state.helper.destroy() end
        state.helper = nil
        storage.factory_station_active[factory.id] = nil
    end
    update_panel(factory, state, inspection_follows)
end

-- A set deduplicates bursts; a saved FIFO prevents low IDs from starving later stations.
local function append(queue, id)
    queue.links[id] = {prev = queue.last}
    if queue.last then queue.links[queue.last].next = id else queue.first = id end
    queue.last = id
end

local function pending_queue()
    local old = storage.factory_station_queue
    if old and old.links then return old end
    local queue = {links = {}}
    storage.factory_station_queue = queue
    storage.factory_station_dirty = storage.factory_station_dirty or {}
    local dirty = storage.factory_station_dirty
    if old then
        -- Saved array FIFO: only the last occurrence of a re-enqueued ID is live.
        for i = old.first, old.last do
            local id = old[i]
            if id and dirty[id] then unlink(queue, id); append(queue, id) end
        end
    end
    for id in pairs(dirty) do if not queue.links[id] then append(queue, id) end end
    return queue
end

local function queue_refresh(factory)
    local queue = pending_queue()
    if not storage.factory_station_dirty[factory.id] then
        append(queue, factory.id)
        storage.factory_station_dirty[factory.id] = factory
    end
    if factory.power_station then factory.power_station.dirty = true end
end

-- Reuse the hull and technology check only within one synchronous prune pass.
local checked_factory, checked_force, checked_surface
local function filter_live(factory, entity)
    local state = factory.power_station
    if not (state and state.ecology > 0 and not state.dirty) then return false end
    if checked_factory ~= factory then
        local permitted, index = allowed(factory)
        if not permitted then return false end
        checked_factory, checked_force, checked_surface = factory, index, factory.inside_surface.index
    end
    if entity.force_index ~= checked_force or entity.surface_index ~= checked_surface then return false end
    local p, a = entity.position, state.bounds
    return p.x >= a[1][1] and p.x < a[2][1] and p.y >= a[1][2] and p.y < a[2][2] and filter_ready(entity)
end

local function invalidate_station(factory)
    if not (factory and factory.built) then return end
    local state = factory.power_station
    if state and state.filter_units and next(state.filter_units) then filters.clear(factory) end
    queue_refresh(factory)
end

function factorissimo.station_port_changed(factory)
    if factory and factory.power_station and factory.power_station.mechanical then invalidate_station(factory) end
end

local function mark_entity(entity, old_surface, old_position)
    if not (entity and entity.valid) or entity.type == "entity-ghost" or entity.name:find("^factory%-specialization%-") then return end
    filters.invalidate(entity)
    local current = remote_api.find_surrounding_factory(entity.surface, entity.position)
    if old_surface and old_surface.valid and old_position then
        local previous = remote_api.find_surrounding_factory(old_surface, old_position)
        if previous ~= current then invalidate_station(previous) end
    end
    invalidate_station(current)
end
factorissimo.station_entity_moved = mark_entity

local function mark_dirty(event)
    mark_entity(event.entity or event.destination)
end
factorissimo.on_event(factorissimo.events.on_built(), mark_dirty)
factorissimo.on_event(factorissimo.events.on_destroyed(), mark_dirty)
factorissimo.on_event({defines.events.on_player_rotated_entity, defines.events.on_entity_settings_pasted,
    defines.events.on_entity_cloned}, mark_dirty)
factorissimo.on_event(defines.events.script_raised_teleported, function(event)
    mark_entity(event.entity, game.get_surface(event.old_surface_index), event.old_position)
end)

local function restore_pending()
    pending_queue()
    for _, factory in pairs(storage.factories) do
        if factory.power_station and factory.power_station.dirty then queue_refresh(factory) end
    end
end

local restore_on_tick = false
factorissimo.on_event(factorissimo.events.on_load(), function()
    restore_on_tick = not (storage.factory_station_queue and storage.factory_station_queue.links)
end)
factorissimo.on_event(factorissimo.events.on_init(), function()
    filters.reset()
    models, graph_cache = {}, {}
    storage.factory_station_active = storage.factory_station_active or {}
    restore_pending()
    restore_on_tick = false
end)

local WORKING, LOW_POWER = defines.entity_status.working, defines.entity_status.low_power
factorissimo.on_event(defines.events.on_tick, function(event)
    if restore_on_tick then restore_pending(); restore_on_tick = false end
    checked_factory = nil
    filters.prune(filter_live, queue_refresh) -- Owned recipients only; no entity searches.
    checked_factory = nil
    local dirty = storage.factory_station_dirty
    local queued = storage.factory_station_queue
    if dirty and (queued and queued.first or not queued and next(dirty)) then
        local queue = pending_queue()
        for _ = 1, 2 do
            local id = queue.first
            if not id then break end
            unlink(queue, id)
            local factory = dirty[id]
            dirty[id] = nil
            -- Revalidate live inputs even after a periodic refresh; the graph is cached.
            if factory and storage.factories[id] == factory then M.refresh(factory) end
        end
    end
    local active = storage.factory_station_active
    if not active then return end
    for id, factory in pairs(active) do
        local state = factory.power_station
        local helper = state and state.helper
        local permitted, force_index = allowed(factory)
        if not permitted or not (helper and helper.valid) then
            M.clear(factory)
        elseif state.dirty then
            state.last_output = 0
        elseif state.meters and not mf.sample(state, event.tick) then
            invalidate_station(factory)
            state.last_output = 0
        elseif state.last_tick ~= event.tick then
            local before, produced = helper.energy, 0
            -- Steam can skip discarded surplus. MF burned with a full buffer or
            -- on another network must still retire its local credit exactly once.
            local network = before < state.capacity and helper.electric_network_id
            if network or state.prices then
                local surface_index = factory.inside_surface.index
                local left, right = state.bounds[1], state.bounds[2]
                local x1, x2, y1, y2 = left[1], right[1], left[2], right[2]
                for _, generator in ipairs(state.generators) do
                    if generator.valid then
                        -- Zero needs no further reads. Disabled/sleeping generators can
                        -- retain nonzero output, so still check both activity and status.
                        local generated = generator.energy_generated_last_tick
                        if generated ~= 0 and generator.active then
                            local status = generator.status
                            if (status == WORKING or status == LOW_POWER)
                                and generator.force_index == force_index and generator.surface_index == surface_index then
                                local p = generator.position
                                if p.x >= x1 and p.x < x2 and p.y >= y1 and p.y < y2 then
                                    local eligible = generated
                                    if state.prices then eligible = mf.debit(state.prices, generator, generated, event.tick) end
                                    if not eligible then invalidate_station(factory); produced = 0; break end
                                    if network and generator.electric_network_id == network then produced = produced + eligible end
                                end
                            end
                        end
                    end
                end
            end
            state.last_output = math.max(0, (state.last_buffer or before) - before)
            helper.energy = credit.refill(before, produced, state.multiplier, state.capacity)
            state.last_buffer, state.last_tick = helper.energy, event.tick
        end
    end
end)

return M
