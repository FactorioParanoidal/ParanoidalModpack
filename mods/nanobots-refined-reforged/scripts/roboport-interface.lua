-------------------------------------------------------------------------------
--[[roboport-interface]]
-------------------------------------------------------------------------------
local events = require('scripts/events')
local interface = require('interface')
local Queue = require('scripts/hash_queue-old')
local queue, queue_ready
local MAX_SCHEDULED_TICKS = 5000
local auto_deconstruct = script.active_mods['AutoDeconstruct']

local floor = math.floor

local function expand_to_area(pos, radius)
    return {left_top = {x = pos.x - radius, y = pos.y - radius}, right_bottom = {x = pos.x + radius, y = pos.y + radius}}
end

-- First value for which func(value, key) is true.
local function find(tbl, func)
    for k, v in pairs(tbl) do
        if func(v, k) then
            return v, k
        end
    end
end

local params_to_check = {
    ['nano-signal-chop-trees'] = {
        action = 'mark_items_or_trees',
        find_type = 'tree',
        item_name = 'wood'
    },
    ['nano-signal-item-on-ground'] = {
        action = 'mark_items_or_trees',
        find_type = 'item-entity'
    },
    ['nano-signal-deconstruct-finished-miners'] = {
        action = 'deconstruct_finished_miners',
        find_type = 'mining-drill'
    },
    ['nano-signal-catch-fish'] = {
        action = 'mark_items_or_trees',
        find_type = 'fish',
        item_name = 'raw-fish'
    }
}

local closest_roboport = 'nano-signal-closest-roboport'

-- Commands come only from the interface's own enabled sections, not from either wire.
-- Sum duplicates with their section multipliers and keep signed wood/fish thresholds.
local function get_commands(behaviour)
    local counts = {}
    for _, section in ipairs(behaviour.sections) do
        if section.active then
            local multiplier = section.multiplier
            for _, filter in pairs(section.filters) do
                local signal = filter.value
                if signal and signal.type == 'virtual' then
                    local name = signal.name
                    if (params_to_check[name] and not (auto_deconstruct and name == 'nano-signal-deconstruct-finished-miners'))
                        or name == closest_roboport then
                        counts[name] = (counts[name] or 0) + (filter.min or 0) * multiplier
                    end
                end
            end
        end
    end
    return counts
end

--- Items of this name in the network. In 2.0 get_contents() is an array, so indexing it by name
--- always gave nil. The name is checked first: tasks queued before the 2.0 names (raw-wood,
--- fish) may still be in a save.
--- @param network LuaLogisticNetwork
--- @param item_name string
--- @return uint
local function network_item_count(network, item_name)
    if prototypes.item[item_name] then
        return network.get_item_count(item_name)
    end
    return 0
end

Queue.mark_items_or_trees = function(data)
    local cell = data.logistic_cell
    if not cell.valid then return end
    local radius, network = cell.construction_radius, cell.logistic_network
    if radius <= 0 or not network or not (data.find_type or data.find_name) then return end
    local reserve = settings.global['nanobots-free-bots-per'].value / 100
    local available = floor(network.available_construction_robots - network.all_construction_robots * reserve)
    if available <= 0 then return end
    if data.value < 0 and data.item_name then
        available = math.min(available, math.ceil(-data.value - network_item_count(network, data.item_name)))
        if available <= 0 then return end
    end

    local owner = cell.owner
    local surface, force, position = owner.surface, owner.force, owner.position
    if surface.find_nearest_enemy {position = position, max_distance = radius * 1.5 + 40, force = force} then return end
    for _, item in pairs(surface.find_entities_filtered{area = expand_to_area(position, radius),
        name = data.find_name, type = data.find_type, limit = 300}) do
        if item.valid and not item.to_be_deconstructed(force) and item.order_deconstruction(force) then
            available = available - 1
            if available <= 0 then break end
        end
    end
end

local function has_resources(miner)
    local _find = function(v, _)
        return v.prototype.resource_category == 'basic-solid' and (v.amount > 0 or v.prototype.infinite_resource)
    end
    local filter = {area = expand_to_area(miner.position, miner.prototype.mining_drill_radius), type = 'resource'}
    if miner.mining_target then
        return (miner.mining_target.amount or 0) > 0
    else
        return find(miner.surface.find_entities_filtered(filter), _find)
    end
end

Queue.deconstruct_finished_miners = function(data)
    if not auto_deconstruct then
        if data.logistic_cell.valid and data.logistic_cell.construction_radius > 0 and data.logistic_cell.logistic_network then
            local owner = data.logistic_cell.owner
            local surface, force, position = owner.surface, owner.force, owner.position
            local filter = {area = expand_to_area(position, data.logistic_cell.construction_radius), type = data.find_type or 'error', force = force}
            for _, miner in pairs(surface.find_entities_filtered(filter)) do
                if not miner.to_be_deconstructed(force) and miner.minable and not miner.has_flag('not-deconstructable') and not has_resources(miner) then
                    miner.order_deconstruction(force)
                end
            end
        end
    end
end

local function prepare_queue(tick)
    if queue_ready then return end
    if not queue then
        queue = Queue()
        storage.cell_queue = queue
    end
    queue:discard_elapsed(tick)
    queue_ready = true
end

local function run_interface(interface, tick)
    local behaviour = interface.get_control_behavior()
    if not (behaviour and behaviour.enabled) then return end
    prepare_queue(tick)
    local slots = MAX_SCHEDULED_TICKS - queue:length()
    if slots <= 0 then return end
    local commands = get_commands(behaviour)
    local active = 0
    for name in pairs(params_to_check) do
        if (commands[name] or 0) ~= 0 then active = active + 1 end
    end
    if active == 0 then return end

    local port = interface.surface.find_entities_filtered{name = 'roboport-interface-main', position = interface.position, limit = 1}[1]
    local logistic_network = port and port.logistic_network
    if not logistic_network or logistic_network.available_construction_robots <= logistic_network.all_construction_robots
        * (settings.global['nanobots-free-bots-per'].value / 100) then return end

    local cells
    if (commands[closest_roboport] or 0) > 0 then
        local port_cell = port.logistic_cell
        local attached = port_cell and find(port_cell.neighbours, function(cell)
            return not cell.mobile and cell.construction_radius > 0
        end)
        if not attached then return end
        cells = {attached}
    else
        cells = logistic_network.cells
    end
    local fdata = storage.forces[port.force.name]
    local spacing = settings.global['nanobots-cell-queue-rate'].value
    -- Inserting into this Lua queue cannot change the network. For multiple
    -- signals reuse cell eligibility, but always read the live queue hash.
    local owners = active > 1 and {} or nil
    local next_tick, last
    for name, param in pairs(params_to_check) do
        local value = commands[name]
        if value and value ~= 0 then
            for _, cell in pairs(cells) do
                local owner = owners and owners[cell]
                if owner == nil then
                    owner = not cell.mobile and cell.construction_radius > 0 and cell.owner
                    if owners then owners[cell] = owner end
                end
                if owner then
                    local hash = queue:get_hash(owner)
                    -- Older pending tasks have the handler name as their key.
                    if not (hash and (hash[name] or hash[param.action])) then
                        next_tick = next_tick or queue:next(fdata._next_cell_tick or tick, spacing, true)
                        last = next_tick()
                        queue:insert({logistic_cell = cell, entity = owner, queue_key = name, action = param.action,
                            find_type = param.find_type, find_name = param.find_name, item_name = param.item_name, value = value}, last)
                        slots = slots - 1
                        if slots == 0 then break end
                    end
                end
            end
        end
        if slots == 0 then break end
    end
    -- Preserve the spacing between real batches; empty scans must not advance the cursor.
    if last then fdata._next_cell_tick = next_tick() end
end

local function execute_interface_queue(event)
    if not queue_ready then prepare_queue(event.tick) end
    if queue[event.tick] then queue:execute(event, events.report_error) end
end
events.on(defines.events.on_tick, execute_interface_queue)

--[Roboport Interface Scanner]--
 local function kill_or_remove_interface_parts(event, destroy)
    if event.entity.name == 'roboport-interface-main' then
        destroy = destroy or event.mod == 'creative-mode'
        local interface = event.entity
        for _, entity in pairs(interface.surface.find_entities_filtered {position = interface.position, force = interface.force}) do
            if entity ~= interface and entity.name:find('^roboport%-interface') then
                if destroy then entity.destroy() else entity.die() end
            end
        end
    end
end
events.on(defines.events.on_entity_died, kill_or_remove_interface_parts)
events.on(
    events.mined_events,
    function(event)
        kill_or_remove_interface_parts(event, true)
    end
)

--Build the interface, after built check the area around it for interface components to revive or create.
local function build_roboport_interface(event)
    local interface = event.entity or event.destination -- on_entity_cloned carries the copy as destination
    if interface and interface.name == 'roboport-interface-main' then
        local pos, force = interface.position, interface.force
        local cc, ra
        for _, entity in pairs(interface.surface.find_entities_filtered {position = pos, force = force}) do
            if entity ~= interface then
                --If we have ghosts either via blueprint or something killed them
                if entity.name == 'entity-ghost' then
                    if entity.ghost_name == 'roboport-interface-cc' then
                        local _, revived = entity.revive()
                        cc = revived or cc
                    elseif entity.ghost_name == 'roboport-interface-scanner' then
                        local _, revived = entity.revive()
                        ra = revived or ra
                    end
                elseif entity.name == 'roboport-interface-cc' then
                    cc = entity
                elseif entity.name == 'roboport-interface-scanner' then
                    ra = entity
                end
            end
        end
        --If neither CC or RA are valid at this point then let us create them.
        if not (cc and cc.valid) then
            cc = interface.surface.create_entity {name = 'roboport-interface-cc', position = pos, force = force}
        end
        if not (ra and ra.valid) then
            ra = interface.surface.create_entity {name = 'roboport-interface-scanner', position = pos, force = force}
        end

        interface.energy = 0
        if cc and cc.valid then
            cc.direction = defines.direction.north
            cc.destructible = false
        end
        if ra and ra.valid then
            ra.backer_name = interface.backer_name
            ra.destructible = false
        end
    end
end
events.on(events.build_events, build_roboport_interface)

local function on_sector_scanned(event)
    if event.radar.name == 'roboport-interface-scanner' then
        local entity = event.radar
        local interface = entity.surface.find_entities_filtered{name = 'roboport-interface-cc', position = entity.position, limit = 1}[1]
        if interface and interface.valid then
            run_interface(interface, event.tick)
        end
    end
end
events.on(defines.events.on_sector_scanned, on_sector_scanned)

local function on_init()
    storage.cell_queue = Queue()
    queue, queue_ready = storage.cell_queue, true
end
events.on('on_init', on_init)

local function on_load()
    queue = storage.cell_queue and Queue(storage.cell_queue)
end
events.on('on_load', on_load)

interface.queue_resets.cell_queue = function()
    on_init()
    for _, fdata in pairs(storage.forces) do
        fdata._next_cell_tick = game.tick
    end
end

interface.queue_counts.cell_queue = function()
    prepare_queue(game.tick)
    return queue:count()
end
