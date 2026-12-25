local model = require('RITEG-model')
local Service = require('RITEG-service')
local tick_handler
local function listen()
    -- Old saves without the derived index are reconciled on the first writable event.
    -- No world access or storage mutations in on_load.
    local needed = not storage.rtg_index or (storage.total_rtgs or 0) > 0
    script.on_event(defines.events.on_tick, needed and tick_handler or nil)
end

local function enroll(row, tick)
    Service.attach(row, tick, storage.threshold)
    local index = #storage.rtgs + 1
    storage.rtgs[index] = row
    storage.rtg_index[row.unit] = index
    storage.total_rtgs = index
end

local function remove(index)
    local list, by_unit = storage.rtgs, storage.rtg_index
    local last, row = #list, list[index]
    if not row then return end
    Service.drop(row)
    by_unit[row.unit] = nil
    if index < last then
        list[index] = list[last]
        by_unit[list[index].unit] = index
        if storage.tick_id == last then storage.tick_id = index end
    end
    list[last] = nil
    storage.total_rtgs = last - 1
    if storage.tick_id >= last then storage.tick_id = 1 end
    if last == 1 then listen() end
end

local function reconcile()
    local tick = game.tick
    local previous, retired = storage.rtgs or {}, storage.retired_rtgs or {}
    local next_row = previous[storage.tick_id or 1]
    local next_entity = next_row and next_row.entity
    local earliest, order, orders, held = {}, {}, {}, {}
    for _, row in pairs(previous) do
        local e = row.entity
        if e and e.valid and model.units[e.name] then
            local id = e.unit_number
            local other = earliest[id]
            -- A previous duplicate can own the curve while a later row
            -- holds the live robot order. They are independent facts.
            if row.pending and (not orders[id] or orders[id].legacy) then orders[id] = row.pending end
            if row.manual_hold then held[id] = true end
            if not other then order[#order + 1] = id end
            if not other or (row.first_tick or tick) < (other.first_tick or tick) then earliest[id] = row end
        end
    end
    for _, row in pairs(previous) do
        local e = row.entity
        local keep = e and e.valid and earliest[e.unit_number]
        if keep ~= row then Service.drop(row, keep) end
    end
    storage.threshold = settings.global[model.threshold].value
    storage.rtgs, storage.rtg_index, storage.total_rtgs, storage.tick_id = {}, {}, 0, 1
    for _, id in ipairs(order) do
        local row = earliest[id]
        row.pending, row.manual_hold = orders[id], held[id]
        row.ordering = nil
        if not (row.first_tick and row.first_power and row.half_life and row.half_life > 0) then
            local replacement = Service.new(row.entity, tick, nil, retired[id], true)
            replacement.render_obj, replacement.heater = row.render_obj, row.heater
            -- Reconstructing a missing decay curve is not permission to
            -- abandon a known order or lift a player's cancellation.
            if row.pending then replacement.pending = row.pending end
            if row.manual_hold then replacement.manual_hold = true end
            replacement.retry_at = row.retry_at
            row = replacement
        end
        enroll(row, tick)
    end
    local names = {}
    for _, name in ipairs(model.names) do if prototypes.entity[name] then names[#names + 1] = name end end
    if #names > 0 then
        for _, surface in pairs(game.surfaces) do
            for _, entity in ipairs(surface.find_entities_filtered{name = names}) do
                local id = entity.unit_number
                if not storage.rtg_index[id] then enroll(Service.new(entity, tick, nil, retired[id]), tick) end
            end
        end
    end
    storage.retired_rtgs = nil
    if next_entity and next_entity.valid then storage.tick_id = storage.rtg_index[next_entity.unit_number] or 1 end
    if prototypes.entity[model.heater] then
        local used = {}
        for _, row in ipairs(storage.rtgs) do
            if row.heater and row.heater.valid then used[row.heater.unit_number] = true end
        end
        for _, surface in pairs(game.surfaces) do
            for _, h in ipairs(surface.find_entities_filtered{name = model.heater}) do
                if not used[h.unit_number] then h.destroy() end
            end
        end
    end
    listen()
end

local function find(e)
    if not (e and e.valid and model.units[e.name]) then return end
    if not storage.rtg_index then reconcile() end
    local i = storage.rtg_index[e.unit_number]
    local row = i and storage.rtgs[i]
    if row and row.entity == e then return row end
end

local function build(event)
    local e = event.entity
    if not (e and e.valid and model.units[e.name]) or find(e) then return end
    enroll(Service.new(e, event.tick), event.tick)
    if storage.total_rtgs == 1 then listen() end
end

local function clone(event)
    local e = event.destination
    if not (e and e.valid) then return end
    -- A copied generator receives its own heater. The separately cloned invisible
    -- accessory would otherwise leave a permanent heat source under an empty tile.
    if e.name == model.heater then e.destroy(); return end
    if not model.units[e.name] then return end
    local source = find(event.source)
    local existing = find(e)
    if existing then
        if source and source ~= existing and existing.first_tick == event.tick then
            existing.first_tick, existing.first_power = source.first_tick, source.first_power
            existing.first_energy, existing.half_life = source.first_energy, source.half_life
            Service.attach(existing, event.tick, storage.threshold)
        end
        return
    end
    enroll(Service.new(e, event.tick, source), event.tick)
    if storage.total_rtgs == 1 then listen() end
end

local function mined(event)
    local buffer, e = event.buffer, event.entity
    if not (buffer and buffer.valid and e and e.valid) then return end
    local spec = model.units[e.name]
    if not spec then return end
    -- Do not heal stacks inserted by other mining listeners, or a stack
    -- containing more than this unit could have returned.
    local left = {[model.casing] = spec.shells, [spec.spent] = spec.cells}
    local quality = e.quality.name
    for i = 1, #buffer do
        local stack = buffer[i]
        if stack.valid_for_read and stack.quality.name == quality then
            local budget = left[stack.name]
            if budget then
                if stack.count <= budget and stack.health < 1 then stack.health = 1 end
                left[stack.name] = math.max(0, budget - stack.count)
            end
        end
    end
end

-- On installing into an existing map, restore only this mod's visible recipes and
-- only if their actual unlock effect exists. Never reset unrelated technology effects.
local function install()
    reconcile()
    for _, force in pairs(game.forces) do
        for _, name in ipairs(model.names) do
            local tech = force.technologies[model.units[name].technology]
            if tech and tech.researched then
                local recharge = model.recharge(name)
                for _, effect in pairs(tech.prototype.effects or {}) do
                    if effect.type == 'unlock-recipe' and (effect.recipe == name or effect.recipe == recharge) then
                        local recipe = force.recipes[effect.recipe]
                        if recipe and not recipe.hidden then recipe.enabled = true end
                    end
                end
            end
        end
    end
end

tick_handler = function(event)
    if not storage.rtg_index then reconcile() end
    local count = storage.total_rtgs
    if count == 0 then return end
    local i = storage.tick_id
    local row = storage.rtgs[i]
    if not (row.entity and row.entity.valid) then remove(i); return end
    -- Advance before invoking callbacks. One owner per tick, including paused and
    -- pending generators, with no quadratic list shifts during mass destruction.
    storage.tick_id = i == count and 1 or i + 1
    Service.visit(row, event.tick)
end

script.on_init(install)
script.on_load(listen)
script.on_configuration_changed(reconcile)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.setting ~= model.threshold then return end
    if not storage.rtg_index then reconcile() end
    local threshold = settings.global[model.threshold].value
    if threshold == storage.threshold then return end -- duplicate settings event, not consent to retry
    storage.threshold = threshold
    -- Cancelling an order can synchronously remove another generator.
    local rows = {}
    for i, row in ipairs(storage.rtgs) do rows[i] = row end
    for _, row in ipairs(rows) do
        if storage.threshold ~= threshold then return end
        if find(row.entity) == row then Service.threshold(row, threshold, event.tick) end
    end
end)
script.on_event(defines.events.on_forces_merged, function(event)
    if not storage.rtg_index then reconcile() end
    local destination = event.destination
    local rows = {}
    for _, row in ipairs(storage.rtgs) do
        if row.entity.valid and row.entity.force == destination then rows[#rows + 1] = row end
    end
    for _, row in ipairs(rows) do
        if not destination.valid then return end
        if find(row.entity) == row then Service.merged(row, event.source_index, destination, event.tick) end
    end
end)
script.on_event(defines.events.on_object_destroyed, function(event)
    if event.type ~= defines.target_type.entity or not storage.rtg_index then return end
    local i = storage.rtg_index[event.useful_id]
    local row = i and storage.rtgs[i]
    if row and row.registration == event.registration_number and row.unit == event.useful_id then remove(i) end
end)

local filters, clones = {}, {}
for _, name in ipairs(model.names) do
    if prototypes.entity[name] then
        filters[#filters + 1] = {filter = 'name', name = name}
        clones[#clones + 1] = {filter = 'name', name = name}
    end
end
if prototypes.entity[model.heater] then clones[#clones + 1] = {filter = 'name', name = model.heater} end
local events = defines.events
for _, id in ipairs({events.on_built_entity, events.on_robot_built_entity, events.script_raised_built,
        events.script_raised_revive, events.on_space_platform_built_entity}) do
    script.on_event(id, build, filters)
end
for _, id in ipairs({events.on_player_mined_entity, events.on_robot_mined_entity, events.on_space_platform_mined_entity}) do
    script.on_event(id, mined, filters)
end
script.on_event(events.on_entity_cloned, clone, clones)
script.on_event(events.on_cancelled_deconstruction, function(event)
    local row = find(event.entity)
    if row then Service.cancelled(row, event.tick) end
end, filters)
script.on_event(events.script_raised_teleported, function(event)
    local row = find(event.entity)
    if row then Service.moved(row, event.tick) end
end, filters)
