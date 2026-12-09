-- Wind as in Paranoidal Beta 8 (Texugo_windgenerator 9.17.0 by Texugo Maldito & Yur_Ra): one wind for the
-- whole game, recalculated every 61 ticks. There it was the temperature of fake steam in a generator
-- that only used 15..100 °C; here the same value sets the share of full power and the shown wind speed.
local tiers = require("tiers")

local UPDATE_TICKS = 61
local PERIODS = { 2, 3, 5, 7, 11, 13, 17, 19, 23, 29 }
local GUI = "twr-wind"
local diode = defines.entity_status_diode

-- Seasons of NightBrightness: the wind is stronger in winter and weaker in summer. The multiplier
-- applies to the output share and the shown speed; output may exceed the nameplate power.
-- It switches when NightBrightness announces the season (checked at every wind update).
local SEASON_MULTIPLIERS = { summer = 0.9, fall = 1, winter = 1.33, spring = 1 }
local MAX_MULTIPLIER = 1
for _, value in pairs(SEASON_MULTIPLIERS) do MAX_MULTIPLIER = math.max(MAX_MULTIPLIER, value) end

local function season_multiplier()
    local api = remote.interfaces["NightBrightness"]
    if not (api and api.get_season) then return 1 end
    local ok, season = pcall(remote.call, "NightBrightness", "get_season")
    return ok and SEASON_MULTIPLIERS[season] or 1
end

local turbine_names, owners = {}, {}
for name, tier in pairs(tiers) do
    turbine_names[#turbine_names + 1] = name
    owners[tier.pole] = name
    owners[tier.base] = name
end
local companion_names = {}
for name in pairs(owners) do companion_names[#companion_names + 1] = name end

local function step(wind)
    wind.x = wind.x + math.random() / 2
    if wind.x >= 1.8e8 then wind.x = 0 end
    local y = 1.5
    for _, period in ipairs(PERIODS) do y = y + math.sin(wind.x / period) end
    wind.t = 0.99 * wind.t + math.random() - 0.5
    wind.z = 0.9 * wind.z + 0.1 * wind.t
    local temperature = 14 * (y + 0.8 * wind.z + 3)
    wind.share = math.min(math.max((temperature - 15) / 85, 0), 1)
    -- Display scale: 3 m/s starts the turbine, 12 m/s gives full power.
    -- Every change of the underlying wind is observed here, including dips between UI polls.
    if wind.share >= 0.999 then wind.full_since = wind.full_since or game.tick
    else wind.full_since = nil end
    wind.speed = math.max(0, 3 + (temperature - 15) * 9 / 85)
    wind.multiplier = season_multiplier()
    wind.output = wind.share * wind.multiplier
end

local function speed_text(wind)
    return string.format("%.1f", wind.speed * (wind.multiplier or 1))
end

local function output(wind)
    return wind.output or wind.share
end

local function percent(wind)
    return math.floor(output(wind) * 100 + 0.5)
end

local function power_text(joules_per_tick)
    local kw = joules_per_tick * 60 / 1000
    if kw >= 1000 then return { "twr.mw", string.format("%.2f", kw / 1000) } end
    return { "twr.kw", string.format("%.1f", kw) }
end

-- Quality bonus (user decision 2026-11-05): +1/12 of the power per quality level, x2 at the quality
-- "Rare" (rare-t5, level 12 in ic-more-qualities) instead of the engine's +30% per level (x4.6 there).
-- Level 0 keeps the engine multiplier: standard x1, defects of ic-more-qualities below it.
local QUALITY_RULE = 2
local function max_power(turbine)
    local quality = turbine.quality
    local multiplier = quality.level > 0 and 1 + quality.level / 12 or quality.default_multiplier
    return tiers[turbine.name].kw * 1000 / 60 * multiplier
end

local function companion_for(record, name)
    local surface, position = record.surface, record.position
    local entity = surface.find_entity(name, position)
        or surface.create_entity{ name = name, position = position, force = record.entity.force }
    if entity then entity.destructible = false end
    return entity
end

local function track_base(record, name)
    local base = companion_for(record, name)
    if not base then return end
    local owners = storage.base_owners or {}
    storage.base_owners = owners
    local registration = script.register_on_object_destroyed(base)
    owners[registration], record.base_registration = record, registration
end

-- Registers the turbine and adopts any helpers already created by the engine.
local function attach(turbine)
    local id = script.register_on_object_destroyed(turbine)
    local record = storage.turbines[id]
    local tier = tiers[turbine.name]
    if not record then
        local max = max_power(turbine)
        turbine.electric_buffer_size = max * MAX_MULTIPLIER
        turbine.power_production = output(storage.wind) * max
        record = { entity = turbine, name = turbine.name, surface = turbine.surface,
            position = turbine.position, max = max, seasonal_buffer = true, quality_rule = QUALITY_RULE }
        storage.turbines[id] = record
    end
    if not (record.pole and record.pole.valid) then record.pole = companion_for(record, tier.pole) end
    if not record.base_registration then track_base(record, tier.base) end
end

-- A turbine owner is a role, not a normal-quality item request.
local function turbine_at(surface, name, position)
    for _, turbine in ipairs(surface.find_entities_filtered({ name = name, position = position, radius = 0.1 })) do
        if turbine.valid and turbine.position.x == position.x and turbine.position.y == position.y then return turbine end
    end
end

-- Rebuilds the registry from the map: turbines from older saves, migrations or other mods.
local function reconcile()
    storage.turbines, storage.base_owners, storage.pending_clones = {}, {}, nil
    for _, surface in pairs(game.surfaces) do
        for _, turbine in pairs(surface.find_entities_filtered({ name = turbine_names })) do
            attach(turbine)
        end
        for _, companion in pairs(surface.find_entities_filtered({ name = companion_names })) do
            if not turbine_at(surface, owners[companion.name], companion.position) then companion.destroy() end
        end
    end
end

local function close(player_index)
    local gui = storage.guis[player_index]
    if gui and gui.frame.valid then gui.frame.destroy() end
    storage.guis[player_index] = nil
end

local function refresh(player_index)
    local gui = storage.guis[player_index]
    local record = gui.entity.valid and gui.frame.valid and storage.turbines[gui.registration]
    if not record then return close(player_index) end
    local wind = storage.wind
    gui.labels.wind.caption = { "twr.wind", speed_text(wind) }
    gui.labels.output.caption = { "twr.output", percent(wind), power_text(output(wind) * record.max) }
    if gui.shown_max ~= record.max then
        gui.labels.max.caption = { "twr.max", power_text(record.max) }
        gui.shown_max = record.max
    end
    local season = gui.labels.season
    if not (season and season.valid) then
        -- A window saved open by a version without the season line: add the line under the others.
        season = gui.labels.max.parent.add({ type = "label" })
        gui.labels.season, gui.shown_season = season, nil
    end
    local multiplier = wind.multiplier or 1
    if gui.shown_season ~= multiplier then
        season.visible = multiplier ~= 1
        local whole, fraction = string.format("%.2f", multiplier):match("^(%d+)%.(%d+)$")
        season.caption = { "twr.season", whole, fraction }
        gui.shown_season = multiplier
    end
end

local function open(player, turbine)
    close(player.index)
    local frame = player.gui.screen.add({ type = "frame", name = GUI, caption = turbine.localised_name, direction = "vertical" })
    frame.auto_center = true
    local inner = frame.add({ type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical" })
    local labels = {}
    for _, key in ipairs({ "wind", "output", "max", "season" }) do labels[key] = inner.add({ type = "label" }) end
    storage.guis[player.index] = {
        frame = frame,
        entity = turbine,
        registration = script.register_on_object_destroyed(turbine),
        labels = labels,
    }
    player.opened = frame
    refresh(player.index)
end

local function update_turbines(wind)
    local share = output(wind)
    local status = {
        diode = share >= 0.5 and diode.green or wind.share > 0 and diode.yellow or diode.red,
        label = { "twr.status", speed_text(wind), percent(wind) },
    }
    for _, record in pairs(storage.turbines) do
        local turbine = record.entity
        if turbine.valid then
            if not record.seasonal_buffer then
                -- Turbines registered before the seasons had a buffer of exactly one tick at full wind.
                turbine.electric_buffer_size = record.max * MAX_MULTIPLIER
                record.seasonal_buffer = true
            end
            if record.quality_rule ~= QUALITY_RULE then
                -- Turbines registered under the engine quality multiplier get the current rule.
                record.max = max_power(turbine)
                turbine.electric_buffer_size = record.max * MAX_MULTIPLIER
                record.quality_rule = QUALITY_RULE
            end
            turbine.power_production = share * record.max
            turbine.custom_status = status
            local pole = record.pole
            if not (pole and pole.valid) then
                record.pole = companion_for(record, tiers[record.name].pole)
            elseif pole.force_index ~= turbine.force_index then
                pole.force = turbine.force -- e.g. a ruin turbine claimed by a player
            end
            -- Old records adopt the base once. Subsequent destruction is event-driven.
            if not record.base_registration then track_base(record, tiers[record.name].base) end
        end
    end
end

local function update()
    local pending = storage.pending_clones
    if pending then
        storage.pending_clones = nil
        for _, turbine in pairs(pending) do if turbine.valid then attach(turbine) end end
    end
    local wind = storage.wind
    step(wind) -- keep the same clock and RNG draws, including maps with no turbines
    if next(storage.turbines) then update_turbines(wind) end
    for player_index in pairs(storage.guis) do refresh(player_index) end
end

-- Inside Factorissimo buildings there is no wind: the turbine goes back to whoever built it.
local function inside_factory(entity)
    local api = remote.interfaces["factorissimo"]
    return api and api.is_factorissimo_surface and remote.call("factorissimo", "is_factorissimo_surface", entity.surface) or false
end

local function refuse(event, turbine)
    local stack = { name = turbine.name, count = 1, quality = turbine.quality.name, health = turbine.health / turbine.max_health }
    local surface, position, force = turbine.surface, turbine.position, turbine.force
    turbine.destroy()
    local inserted = 0
    local player = event.player_index and game.get_player(event.player_index)
    local robot = event.robot
    if player then
        local inventory = player.get_main_inventory()
        if inventory then inserted = inventory.insert(stack) end
        player.create_local_flying_text({ text = { "twr.no-wind-indoors" }, position = position })
    elseif robot and robot.valid then
        local cargo = robot.get_inventory(defines.inventory.robot_cargo)
        if cargo then inserted = cargo.insert(stack) end
    end
    if inserted < 1 then
        surface.spill_item_stack({ position = position, stack = stack, enable_looted = true, force = force, allow_belts = false })
    end
end

local function on_built(event)
    local turbine = event.entity
    if inside_factory(turbine) then return refuse(event, turbine) end
    attach(turbine)
end

local function on_cloned(event)
    local turbine = event.destination
    if not (turbine and turbine.valid and tiers[turbine.name]) then return end
    -- An area clone may create the helpers after the turbine. Adopt them after the
    -- whole operation, rather than duplicating poles or discarding copied wires.
    if inside_factory(turbine) then
        -- A clone did not pay for placement, so there is no item to return.
        turbine.destroy()
        return
    end
    turbine.power_production = 0
    local pending = storage.pending_clones or {}
    storage.pending_clones = pending
    pending[script.register_on_object_destroyed(turbine)] = turbine
end

local function on_destroyed(event)
    local id = event.registration_number
    local owners = storage.base_owners
    local owner = owners and owners[id]
    if owner then
        owners[id] = nil
        if owner.base_registration == id then owner.base_registration = nil end
        return
    end
    if storage.pending_clones then storage.pending_clones[id] = nil end
    local record = storage.turbines[id]
    if not record then return end
    storage.turbines[id] = nil
    local base_id = record.base_registration
    if base_id and owners and owners[base_id] == record then owners[base_id] = nil end
    local surface = record.surface
    -- After a fast replace the new turbine already uses the same pole and base.
    if not surface.valid or turbine_at(surface, record.name, record.position) then return end
    local tier = tiers[record.name]
    for _, name in ipairs({ tier.pole, tier.base }) do
        local companion = surface.find_entity(name, record.position)
        if companion then companion.destroy() end
    end
end

script.on_init(function()
    storage.wind = { x = 0, t = 0, z = 2 }
    step(storage.wind)
    storage.guis = {}
    reconcile()
end)

script.on_configuration_changed(reconcile)
script.on_nth_tick(UPDATE_TICKS, update)

-- Read-only API: EvoUI shows the seasonal wind multiplier on request;
-- MxlChievements reads the share of the wind itself (calm and storm), before the season.
remote.add_interface("Wind-Turbines-Reforged", {
    get_season_multiplier = function(season) return SEASON_MULTIPLIERS[season] end,
    get_wind = function()
        local wind = storage.wind
        if not wind then return nil end
        return { share = wind.share, full_since = wind.full_since, multiplier = wind.multiplier or 1, output = output(wind), speed = wind.speed }
    end,
})

local filters = {}
for _, name in ipairs(turbine_names) do filters[#filters + 1] = { filter = "name", name = name } end
for _, id in ipairs({
    defines.events.on_built_entity,
    defines.events.on_robot_built_entity,
    defines.events.script_raised_built,
    defines.events.script_raised_revive,
}) do
    script.on_event(id, on_built, filters)
end
script.on_event(defines.events.on_entity_cloned, on_cloned, filters)
script.on_event(defines.events.on_object_destroyed, on_destroyed)

script.on_event("twr-open-turbine", function(event)
    local player = game.get_player(event.player_index)
    local turbine = player.selected
    if turbine and tiers[turbine.name] then open(player, turbine) end
end)

script.on_event(defines.events.on_gui_closed, function(event)
    if event.element and event.element.valid and event.element.name == GUI then close(event.player_index) end
end)
