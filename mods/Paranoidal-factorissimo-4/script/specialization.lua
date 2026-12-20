local indicators = require("script.specialization-indicators")
local inspection = require("script.specialization-inspection")
local station = require("script.power-station")

local TECH = "factory-specialization-optimization"
local PERIOD = 10 * 60
local THRESHOLDS = {10, 20, 40}
local TYPES = {"assembling-machine", "furnace"}
local CHANNELS = {"speed", "consumption"}
local PREFIX = "factory-specialization-"
local INSPECT_INPUT = PREFIX .. "inspect"
local INSPECT_ROWS = {[PREFIX .. "speed"] = 1, [PREFIX .. "efficiency"] = 2}

local function eligible(factory)
    local building, force, surface = factory.building, factory.force, factory.inside_surface
    if not (factory.built and not factory.inactive and factory.layout and building and building.valid
        and force and force.valid and building.force == force and surface and surface.valid) then return false end
    local tech = force.technologies[TECH]
    return tech and tech.researched
end

local function change_effect(entity, entry, speed, consumption, effect)
    effect = effect or entity.local_effect
    if not effect then return end
    local changed = false
    for i, channel in ipairs(CHANNELS) do
        local delta = i == 1 and speed or consumption
        local base = effect[channel] or 0
        local old = entry[channel]
        -- Keep unrelated channels and any same-channel replacement another script made since our write.
        if old and base == old.written then base = old.base end
        local value = math.min(1000, math.max(-1000, math.floor((base + delta) * 10000 + 0.5) / 10000))
        if value ~= (effect[channel] or 0) then
            effect[channel] = value
            changed = true
        end
        if delta == 0 then
            entry[channel] = nil
        elseif not old or old.base ~= base or old.written ~= value then
            entry[channel] = {base = base, written = value}
        end
    end
    if changed then
        entity.local_effect = effect
        -- The engine stores four decimals; compare against what actually survived the write.
        local actual = entity.local_effect
        for _, channel in ipairs(CHANNELS) do
            if entry[channel] then entry[channel].written = actual[channel] or 0 end
        end
    end
end

-- A prototype may advertise local effects while the actual entity has no receiver.
-- Keep workshop membership separate from ownership of a live effect.
local function forget_unavailable(unit, entry)
    local owner = storage.factories[entry.factory_id]
    local state = owner and owner.specialization
    if state then state.units[unit] = nil end
    storage.factory_specialization_effects[unit] = nil
end

local function release(unit, entry)
    if entry.entity.valid then change_effect(entry.entity, entry, 0, 0) end
    storage.factory_specialization_effects[unit] = nil
end

local function clear(factory)
    station.clear(factory, true)
    local state = factory.specialization
    if not state then return end
    local slots = storage.factory_specialization_slots
    local slot = slots and slots[factory.id % PERIOD]
    if slot then slot[factory.id] = nil end
    for unit in pairs(state.units) do
        local entry = storage.factory_specialization_effects[unit]
        if entry and entry.factory_id == factory.id then release(unit, entry) end
    end
    inspection.clear(factory)
    indicators.clear(state)
    factory.specialization = nil
end
factorissimo.clear_factory_specialization = clear

local function sync(factory)
    local slots = storage.factory_specialization_slots
    if not slots then return end
    if not eligible(factory) then
        clear(factory)
        return
    end
    factory.specialization = factory.specialization or {units = {}}
    local index = factory.id % PERIOD
    local slot = slots[index] or {}
    slots[index] = slot
    slot[factory.id] = factory
end
factorissimo.sync_factory_specialization = sync

-- Eligibility and IC twin identity are prototype properties, not per-machine state.
local models = {}
local has_ic = script.active_mods["ic-more-qualities"] ~= nil
local function model_of(entity)
    local name = entity.name
    local model = models[name]
    if model ~= nil then return model end
    if name:find("^rsc%-silo%-stage") then
        models[name] = false
        return false
    end
    local receiver = entity.prototype.effect_receiver
    if not (receiver and receiver.uses_local_effects) then
        models[name] = false
        return false
    end
    local base = has_ic and (name:match("^(.+)%-ic%-mode%-careful$") or name:match("^(.+)%-ic%-mode%-precise$"))
    model = base and prototypes.entity[base] and base or name
    -- These machines exchange energy, not workshop throughput. The regular apply
    -- pass also releases any workshop contribution left on them by older saves.
    if station.energy_converter(model) then model = false end
    models[name] = model
    return model
end

-- A snapshot is local to this scan. String keys index the same records as
-- the dense prefix used by sort, indicators and tier selection.
local function group_for(groups, key, model, recipe)
    local group = groups[key]
    if not group then
        group = {model = model, recipe = recipe, count = 0}
        groups[key] = group
        groups[#groups + 1] = group
    end
    return group
end

local function precedes(a, b)
    if a.count ~= b.count then return a.count > b.count end
    if a.model ~= b.model then return a.model < b.model end
    return (a.recipe or "") < (b.recipe or "")
end

local function tier_for(groups, total)
    for _, group in ipairs(groups) do
        if group.recipe ~= "" then -- A machine without a recipe cannot qualify for the series.
            if 10 * group.count < 9 * total then return 0 end
            for i = #THRESHOLDS, 1, -1 do
                if group.count >= THRESHOLDS[i] then return i end
            end
            return 0
        end
    end
    return 0
end

local function snapshot(factory, viewed, inspect_only)
    local machines, series, park = {}, {}, {}
    local machine_series, machine_models = viewed and {}, viewed and {}
    local station_blocker, family, batch
    local has_engine = false
    local best_series, best_model = 0, 0
    local area = factorissimo.factory_interior_area(factory)
    local left, right = area[1], area[2]
    for _, machine in ipairs(factory.inside_surface.find_entities_filtered {area = area, type = TYPES, force = factory.force}) do
        local p = machine.position
        -- The engine's area query uses bounding boxes; the machine's centre determines its floor.
        if p.x >= left[1] and p.x < right[1] and p.y >= left[2] and p.y < right[2] then
            if not has_engine and not inspect_only and station.mechanical_engine(machine.name) then has_engine = true end
            if not inspect_only and not station_blocker and machine.unit_number and station.workshop_blocker(machine) then
                station_blocker = machine
            end
            local model = model_of(machine)
            if model then
                local recipe = machine.get_recipe()
                local name = recipe and recipe.name
                if not name and machine.type == "furnace" then
                    local previous = machine.previous_recipe
                    local id = previous and previous.name
                    name = type(id) == "string" and id or (id and id.name)
                end
                name = name or ""
                local i = #machines + 1
                machines[i] = machine
                if not family or family.model ~= model then family = group_for(park, model, model) end
                if not batch or batch.model ~= model or batch.recipe ~= name then
                    batch = group_for(series, model .. "\0" .. name, model, name)
                end
                family.count, batch.count = family.count + 1, batch.count + 1
                if viewed then
                    machine_models[i], machine_series[i] = family, batch
                    if name ~= "" and batch.count > best_series then best_series = batch.count end
                    if family.count > best_model then best_model = family.count end
                end
            end
        end
    end
    -- A hover needs only the maxima. The scheduled panels still get the full sorted lists.
    if not inspect_only then
        if series[2] then table.sort(series, precedes) end
        if park[2] then table.sort(park, precedes) end
    end
    if not viewed then return machines, series, park, nil, station_blocker, area, has_engine end
    -- Tied candidates share the highlight; an unconfigured machine can never lead a speed series.
    local matches = machine_series
    for i, group in ipairs(machine_series) do
        matches[i] = (group.recipe ~= "" and group.count == best_series and 1 or 0)
            + (machine_models[i].count == best_model and 2 or 0)
    end
    return machines, series, park, matches, station_blocker, area, has_engine
end

local function apply(state, factory_id, machines, speed, efficiency)
    local enabled = speed > 0 or efficiency > 0
    if not enabled and not next(state.units) then return end
    local applied = storage.factory_specialization_effects
    local units = {}
    if enabled then
        local speed_delta, consumption_delta = speed * 0.05, -efficiency * 0.05
        for _, machine in ipairs(machines) do
            local unit, effect = machine.unit_number, machine.local_effect
            local entry = applied[unit]
            if effect then
                entry = entry or {entity = machine}
                entry.factory_id = factory_id
                change_effect(machine, entry, speed_delta, consumption_delta, effect)
                applied[unit] = entry
                units[unit] = true
            elseif entry then
                forget_unavailable(unit, entry)
            end
        end
    end
    for unit in pairs(state.units) do
        local entry = applied[unit]
        if not units[unit] and entry and entry.factory_id == factory_id then release(unit, entry) end
    end
    state.units = units
end

-- A first viewer may need marks between samples, never a new gameplay sample.
local function inspect(factory, player)
    local state = factory and factory.specialization
    if state and inspection.viewed(factory) and not inspection.has_snapshot(factory) and eligible(factory) then
        local machines, _, _, matches = snapshot(factory, true, true)
        inspection.update(factory, machines, matches, state.speed_tier or 0, state.efficiency_tier or 0)
    else
        inspection.redraw(player)
    end
end

local function refresh(factory, tick)
    if not eligible(factory) then clear(factory); return end
    local state = factory.specialization
    if not state then return end
    local viewed = inspection.viewed(factory)
    local machines, series, park, matches, station_blocker, area, has_engine = snapshot(factory, viewed)
    local speed, efficiency = tier_for(series, #machines), tier_for(park, #machines)
    apply(state, factory.id, machines, speed, efficiency)
    state.speed_tier, state.efficiency_tier = speed, efficiency
    indicators.update(factory, state, series, park, #machines, speed, efficiency, THRESHOLDS)
    station.refresh(factory, station_blocker, true, area, has_engine)
    state.tick = tick
    inspection.update(factory, machines, matches, speed, efficiency)
    return true
end

factorissimo.on_event(factorissimo.events.on_init(), function()
    inspection.reset()
    storage.factory_specialization_slots = {}
    storage.factory_specialization_effects = storage.factory_specialization_effects or {}
    storage.factory_specialization_markers = storage.factory_specialization_markers or {}
    for _, factory in pairs(storage.factories) do sync(factory) end
end)

factorissimo.on_event(defines.events.on_tick, function(event)
    local slots = storage.factory_specialization_slots
    local slot = slots and slots[event.tick % PERIOD]
    if not slot then return end
    for _, factory in pairs(slot) do refresh(factory, event.tick) end
end)

local function sync_force(force)
    for _, factory in pairs(storage.factories or {}) do
        if factory.force == force then sync(factory) end
    end
end

factorissimo.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, function(event)
    if event.research.name == TECH then sync_force(event.research.force) end
end)

factorissimo.on_event({defines.events.on_force_reset, defines.events.on_technology_effects_reset}, function(event)
    sync_force(event.force)
end)

factorissimo.on_event(defines.events.on_forces_merged, function(event)
    sync_force(event.destination)
end)

local function selected_row(player)
    local entity = player.selected
    local index = entity and entity.valid and INSPECT_ROWS[entity.name]
    if not index then return end
    local markers = storage.factory_specialization_markers
    local id = markers and markers[entity.unit_number]
    local factory = id and storage.factories[id]
    local state = factory and factory.specialization
    local row = state and state.rows and state.rows[index]
    if row and row.marker == entity and inspection.at_factory(player, factory) then return factory, index, entity end
end

factorissimo.on_event(defines.events.on_selected_entity_changed, function(event)
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    local factory, row = selected_row(player)
    if inspection.select(player, factory, row, false) then
        inspect(factory, player)
    end
end)

factorissimo.on_event(INSPECT_INPUT, function(event)
    if event.in_gui then return end
    local player = game.get_player(event.player_index)
    if not (player and player.valid) then return end
    local factory, row, marker = selected_row(player)
    if not marker then return end
    -- Ignore stale world selection when the operating click was outside the plate.
    local p, box = event.cursor_position, marker.selection_box
    if p.x < box.left_top.x or p.x > box.right_bottom.x or p.y < box.left_top.y or p.y > box.right_bottom.y then return end
    if inspection.select(player, factory, row, true) then
        inspect(factory, player)
    end
end)

factorissimo.on_event(defines.events.on_player_changed_position, inspection.position_changed)
factorissimo.on_event({defines.events.on_player_changed_surface, defines.events.on_player_changed_force,
    defines.events.on_player_controller_changed, defines.events.on_player_died, defines.events.on_player_joined_game,
    defines.events.on_player_left_game, defines.events.on_player_removed}, function(event)
    inspection.drop(event.player_index)
end)

factorissimo.on_event(defines.events.on_entity_cloned, function(event)
    local effects = storage.factory_specialization_effects
    if not (effects and next(effects)) then return end
    local source, destination = event.source, event.destination
    if not (source.valid and destination.valid and (source.type == TYPES[1] or source.type == TYPES[2])) then return end
    local entry = effects[source.unit_number]
    -- If the clone carries local effects, strip only the source's owned contribution. The next
    -- snapshot can give the destination the bonus of its own floor, if any.
    if not entry then return end
    if not source.local_effect then forget_unavailable(source.unit_number, entry); return end
    change_effect(destination, {speed = entry.speed, consumption = entry.consumption}, 0, 0)
end)
