local events = require('scripts/events')
local interface = require('interface')
local Queue = require('scripts/hash_queue-old')
local queue, ready
local CAP = 5000
local MAIN, PROGRAM, RADAR = 'roboport-interface-main', 'roboport-interface-cc', 'roboport-interface-scanner'
local NEAREST = 'nano-signal-closest-roboport'
local MINERS = 'nano-signal-deconstruct-finished-miners'
local signals = {
    ['nano-signal-chop-trees']={action='mark_items_or_trees', type='tree', item='wood'},
    ['nano-signal-item-on-ground']={action='mark_items_or_trees', type='item-entity'},
    [MINERS]={action='deconstruct_finished_miners', type='mining-drill'},
    ['nano-signal-catch-fish']={action='mark_items_or_trees', type='fish', item='raw-fish'},
}
local auto_mining = script.active_mods.AutoDeconstruct

local function same_position(a, b)
    return a.x == b.x and a.y == b.y
end

local function part(surface, position, force, name)
    for _, entity in pairs(surface.find_entities_filtered{name=name, position=position, force=force}) do
        if same_position(entity.position, position) then return entity end
    end
end

-- Use the local program, not the wire contents. Multiple active sections
-- can cancel one another or multiply a signed threshold.
local function commands(cc)
    local behavior = cc.get_control_behavior()
    if not (behavior and behavior.enabled) then return end
    local result = {}
    for _, section in ipairs(behavior.sections) do
        if section.active then
            local multiplier = section.multiplier
            for _, filter in pairs(section.filters) do
                local signal = filter.value
                if signal and signal.type == 'virtual' then
                    local name = signal.name
                    if name == NEAREST or signals[name] and not (auto_mining and name == MINERS) then
                        result[name] = (result[name] or 0) + (filter.min or 0) * multiplier
                    end
                end
            end
        end
    end
    return result
end

local function closest(port)
    local cell = port.logistic_cell
    if not (cell and cell.valid) then return end
    local pos, best, dist, number = port.position
    for _, other in pairs(cell.neighbours) do
        if other.valid and not other.mobile and other.construction_radius > 0 then
            local owner = other.owner
            if owner and owner.valid and owner.force == port.force then
                local p = owner.position
                local d = (p.x-pos.x)^2 + (p.y-pos.y)^2
                local id = owner.unit_number or 0
                if not best or d < dist or (d == dist and id < number) then best, dist, number = other, d, id end
            end
        end
    end
    return best
end

local function budget(network)
    local reserve = math.ceil(network.all_construction_robots * settings.global['nanobots-free-bots-per'].value / 100)
    return network.available_construction_robots - reserve
end

local function missing(network, name, wanted)
    if not prototypes.item[name] then return 0 end
    for quality in pairs(prototypes.quality) do
        wanted = wanted - network.get_item_count{name=name, quality=quality}
        if wanted <= 0 then return 0 end
    end
    return math.ceil(wanted)
end

-- Batches can wait many seconds. A program disabled in the meantime, an
-- isolated port, a new owner or a moved cell cannot authorise the old order.
local function authorize(data)
    local port, cc, cell = data.port, data.program, data.logistic_cell
    if not (port and port.valid and cc and cc.valid and cell and cell.valid and not cell.mobile) then return end
    local owner, network = cell.owner, cell.logistic_network
    if not (owner and owner.valid and owner == data.entity and owner.force_index == data.force_index
        and network and network.valid and network == port.logistic_network and cell.construction_radius > 0
        and port.force == owner.force and port.force == cc.force and port.surface == cc.surface and port.surface == owner.surface
        and same_position(port.position, cc.position) and not port.to_be_deconstructed()) then return end
    local values = commands(cc)
    local value = values and values[data.queue_key]
    if not value or value == 0 or ((values[NEAREST] or 0) > 0 and closest(port) ~= cell) then return end
    local count = budget(network)
    local spec = signals[data.queue_key]
    if count <= 0 or not spec then return end
    if value < 0 and spec.item then
        count = math.min(count, missing(network, spec.item, -value))
        if count <= 0 then return end
    end
    local radius, pos = cell.construction_radius, owner.position
    if owner.surface.find_nearest_enemy{position=pos, max_distance=radius*1.5+40, force=owner.force} then return end
    return count, {area={{pos.x-radius, pos.y-radius}, {pos.x+radius, pos.y+radius}}, type=spec.type, to_be_deconstructed=false},
        network, pos, radius, value, values[NEAREST]
end

local function has_resources(miner)
    if miner.mining_target then return true end
    local categories = miner.prototype.resource_categories
    local area = miner.mining_area
    if not categories or not area then return true end
    for _, resource in pairs(miner.surface.find_entities_filtered{area=area, type='resource'}) do
        local prototype = resource.prototype
        if categories[prototype.resource_category] and (prototype.infinite_resource or resource.amount > 0) then return true end
    end
    return false
end

local function execute(data)
    local count, filter, network, origin, radius, command, nearest = authorize(data)
    if not count then return end
    local owner, cell, port, cc = data.entity, data.logistic_cell, data.port, data.program
    local surface, force = owner.surface, owner.force
    local issued = false
    local miners = data.queue_key == MINERS
    if miners then filter.force = force else filter.limit = 300 end
    for _, target in pairs(surface.find_entities_filtered(filter)) do
        if target.valid and target.surface == surface and not target.to_be_deconstructed() and (not miners or
            (target.force == force and target.minable and not target.has_flag('not-deconstructable') and not has_resources(target))) then
            -- Marking raises an immediate event. Stop a stale batch without
            -- repeating the area, enemy and stock searches for every target.
            if issued then
                if not (owner.valid and owner.force == force and owner.surface == surface and same_position(owner.position, origin)
                    and cell.valid and cell.owner == owner and cell.construction_radius == radius
                    and network.valid and cell.logistic_network == network and port.valid and port.logistic_network == network
                    and cc.valid and port.force == force and cc.force == force and port.surface == surface and cc.surface == surface
                    and same_position(port.position, cc.position) and not port.to_be_deconstructed()) then break end
                local values = commands(cc)
                if not values or values[data.queue_key] ~= command or values[NEAREST] ~= nearest then break end
                count = math.min(count, budget(network))
                if count <= 0 then break end
            end
            if target.order_deconstruction(force) then
                issued = true
                count = count - 1
                if count <= 0 then break end
            end
        end
    end
end
Queue.mark_items_or_trees = execute
Queue.deconstruct_finished_miners = execute

local function prepare(tick)
    if ready then return end
    if not queue then queue = Queue(); storage.cell_queue = queue end
    -- A joining peer also runs on_load. Never prune live rows solely because
    -- that peer's local references were restored on this tick.
    if not queue._bound then
        queue:discard_elapsed(tick)
        if queue:length() == 0 then
            for _, state in pairs(storage.forces or {}) do state._next_cell_tick = nil end
        end
        queue._bound = true
    end
    ready = true
end

local function scan(radar, tick)
    local surface, pos, force = radar.surface, radar.position, radar.force
    local cc = part(surface, pos, force, PROGRAM)
    local values = cc and commands(cc)
    if not values then return end
    local active = {}
    for key in pairs(signals) do
        if (values[key] or 0) ~= 0 then active[#active+1] = key end
    end
    if not active[1] then return end
    prepare(tick)
    local slots = CAP - queue:length()
    if slots <= 0 then return end
    local port = part(surface, pos, force, MAIN)
    local network = port and port.logistic_network
    if not (network and network.valid) or port.to_be_deconstructed() or budget(network) <= 0 then return end
    local cells
    if (values[NEAREST] or 0) > 0 then
        local cell = closest(port)
        if not cell then return end
        cells = {cell}
    else cells = network.cells end
    local total = #cells * #active
    if total == 0 then return end
    local state = storage.forces[force.name]
    if not state then state = {index=force.name, name=force.name}; storage.forces[force.name] = state end
    local spacing = settings.global['nanobots-cell-queue-rate'].value
    local cursors = storage.nano_interface_cursors or {}
    local start = cursors[port.unit_number] or 0
    local next_tick, last
    -- Interleave active signals by cell; resume after the last scheduled
    -- cell/signal pair if a large network hits the shared queue cap.
    for step = 0, total - 1 do
        local slot = (start + step) % total
        local name = active[slot % #active + 1]
        local spec = signals[name]
        local cell = cells[math.floor(slot / #active)+1]
        if cell.valid and not cell.mobile and cell.construction_radius > 0 then
            local owner = cell.owner
            if owner and owner.valid and owner.force == force then
                local hash = queue:get_hash(owner)
                if not (hash and (hash[name] or hash[spec.action])) then
                    next_tick = next_tick or queue:next(state._next_cell_tick or tick, spacing, true)
                    last = next_tick()
                    queue:insert({entity=owner, program=cc, port=port, logistic_cell=cell, force_index=force.index,
                        queue_key=name, action=spec.action}, last)
                    slots = slots - 1
                    if slots == 0 then
                        cursors[port.unit_number] = (slot+1) % total
                        storage.nano_interface_cursors = cursors
                        break
                    end
                end
            end
        end
    end
    if last then state._next_cell_tick = last end
    if slots > 0 then cursors[port.unit_number] = nil end
end

local function install(port, clone)
    if not (port and port.valid and port.name == MAIN) then return end
    local pos, force, surface = port.position, port.force, port.surface
    local parts, ghosts = {}, {}
    for _, entity in pairs(surface.find_entities_filtered{position=pos, force=force, name={PROGRAM, RADAR, 'entity-ghost'}}) do
        if same_position(pos, entity.position) then
            if entity.type == 'entity-ghost' then ghosts[entity.ghost_name] = entity
            else parts[entity.name] = entity end
        end
    end
    for _, name in ipairs{PROGRAM, RADAR} do
        local child, ghost = parts[name], ghosts[name]
        if not child and ghost and ghost.valid then
            local _, revived = ghost.revive()
            child = revived
        end
        if not (child and child.valid) then
            child = surface.create_entity{name=name, position=pos, force=force, quality=port.quality}
        end
        if child and child.valid then
            child.destructible = false
            if name == RADAR then child.backer_name = port.backer_name
            elseif not clone then child.direction = defines.direction.north end
        end
    end
    if not clone then port.energy = 0 end
end

local function remove(event)
    local port = event.entity
    if not (port and port.valid and port.name == MAIN) then return end
    local pos = port.position
    if storage.nano_interface_cursors then storage.nano_interface_cursors[port.unit_number] = nil end
    local died = event.name == defines.events.on_entity_died
    for _, part in pairs(port.surface.find_entities_filtered{position=pos, force=port.force, name={PROGRAM, RADAR}}) do
        if part.valid and same_position(part.position, pos) then
            if died then part.die() end
            if part.valid then part.destroy() end
        end
    end
end

events.on(defines.events.on_entity_died, remove)
events.on(events.mined_events, remove)
events.on(events.build_events, function(event)
    local port = event.destination or event.entity
    if not (port and port.valid and port.name == MAIN) then return end
    if event.destination then
        -- Area cloning may deliver the main body before either of its two
        -- companions. Reuse cloned circuits rather than creating a duplicate.
        local pending = storage.nano_interface_clones or {}
        pending[port.unit_number] = {port=port, tick=event.tick+1}
        storage.nano_interface_clones = pending
    else install(port, false) end
end)

events.on(defines.events.on_sector_scanned, function(event)
    local radar = event.radar
    if radar and radar.valid and radar.name == RADAR then scan(radar, event.tick) end
end)

events.on(defines.events.on_tick, function(event)
    local pending = storage.nano_interface_clones
    if pending then
        for number, row in pairs(pending) do
            if row.tick <= event.tick then pending[number] = nil; install(row.port, true) end
        end
        if not next(pending) then storage.nano_interface_clones = nil end
    end
    if not ready then prepare(event.tick) end
    if queue[event.tick] then queue:execute(event, events.report_error) end
end)

local function reset()
    queue, ready = Queue(), true
    queue._bound = true
    storage.cell_queue, storage.nano_interface_cursors = queue, nil
    for _, state in pairs(storage.forces or {}) do state._next_cell_tick = nil end
end

events.on('on_init', reset)
events.on('on_load', function() queue, ready = storage.cell_queue and Queue(storage.cell_queue), false end)
interface.queue_resets.cell_queue = reset
interface.queue_counts.cell_queue = function() prepare(game.tick); return queue:count() end
