---@type table<string, number|false> valve name -> prototype default threshold; false for one-way
local valves = {}
for _, valve in ipairs(require("config")) do
    local prototype = prototypes.entity[valve.name]
    valves[valve.name] = prototype.valve_mode ~= "one-way" and prototype.valve_threshold or false
end

---@param entity LuaEntity
---@return string name of the entity, or of the entity in the ghost
local function real_name(entity)
    local name = entity.name
    return name == "entity-ghost" and entity.ghost_name or name
end

--------------------------------------------------------------------------------
-- Bad connections: a pump whose input is connected to a valve output bypasses
-- the valve (engine limitation, confirmed by raiguard). Only warn: 87% of
-- 134 votes on the Py Discord wanted a warning instead of destroying the valve.

---@param entity LuaEntity
---@param flow_direction "input"|"output"
---@param matches fun(owner: LuaEntity): boolean
---@return LuaEntity? target entity reached through a connection of this direction
local function connected(entity, flow_direction, matches)
    -- Both valves and pumps have exactly one fluidbox.
    -- Factorio 2.1: LuaEntity::fluidbox was removed; PipeConnection::target is the connected entity.
    for _, connection in pairs(entity.get_fluid_box_pipe_connections(1) or {}) do
        local target = connection.target
        if target and connection.flow_direction == flow_direction and matches(target) then return target end
    end
end

---@param a LuaEntity
---@param out_dir "input"|"output" direction of `a` towards `b`
---@param is_b fun(owner: LuaEntity): boolean
---@param in_dir "input"|"output" direction of `b` back towards `a`
local function linked(a, out_dir, is_b, in_dir)
    local target = connected(a, out_dir, is_b)
    return target ~= nil and connected(target, in_dir, function(owner) return owner == a end) ~= nil
end

local function is_pump(owner) return owner.type == "pump" end
local function is_valve(owner) return valves[owner.name] ~= nil end
local function valve_is_bad(valve) return linked(valve, "output", is_pump, "input") end
local function pump_is_bad(pump) return linked(pump, "input", is_valve, "output") end

---@type table<string, fun(entity: LuaEntity): boolean>
local bad_connection_check = {}
for name in pairs(valves) do bad_connection_check[name] = valve_is_bad end
for name, prototype in pairs(prototypes.get_entity_filtered{ { filter = "type", type = "pump" } }) do
    if not prototype.hidden then bad_connection_check[name] = pump_is_bad end
end

---@param receiver LuaForce|LuaPlayer
---@param bad LuaEntity[]
local function print_bad(receiver, bad)
    for _, valve in pairs(bad) do
        receiver.print{ "valves.warn-found-at", "[entity=" .. valve.name .. "]", valve.gps_tag }
    end
end

---@param entity LuaEntity
---@param player_index uint?
local function check_connection(entity, player_index)
    local check = bad_connection_check[real_name(entity)]
    if not (check and check(entity)) then return end
    local player = player_index and game.get_player(player_index)
    if player then
        player.play_sound{ path = "utility/cannot_build" }
        player.create_local_flying_text{
            text = { "valves.flying-warning-bad-connection" },
            position = entity.position,
            surface = entity.surface,
            color = { r = 1, g = 0, b = 0 },
            speed = 0.7,
            time_to_live = 120,
        }
    else
        entity.force.play_sound{ path = "utility/cannot_build" }
        entity.force.print{ "valves.warn-all-found-extended", 1 }
        print_bad(entity.force, { entity })
    end
end

local valve_names = {}
for name in pairs(valves) do valve_names[#valve_names + 1] = name end

---@param force LuaForce
---@param presence table<uint32, table<uint32, boolean>>?
---@return LuaEntity[]
local function find_bad_valves(force, presence)
    local bad = {}
    for _, surface in pairs(game.surfaces) do
        if not presence or presence[surface.index][force.index] then
            for _, valve in pairs(surface.find_entities_filtered{ name = valve_names, force = force }) do
                if valve_is_bad(valve) then bad[#bad + 1] = valve end
            end
        end
    end
    return bad
end

commands.add_command("valves-find-bad-connections", { "valves.warn-command-help" }, function(command)
    if not command.player_index then
        local message = 'Проверка клапанов относится к команде игрока. Запустите её в игре.'
        localised_print(message)
        rcon.print(message)
        return
    end
    local player = game.get_player(command.player_index)
    if not player then return end
    local bad = find_bad_valves(player.force)
    if #bad == 0 then
        player.print{ "valves.warn-all-found-none" }
    else
        player.print{ "valves.warn-all-found", #bad }
        print_bad(player, bad)
    end
end)

--------------------------------------------------------------------------------
-- Building and rotating

local function on_built_or_rotated(event)
    local entity = event.entity
    if entity and entity.valid then
        check_connection(entity, event.player_index)
    end
end

local build_filters = {}
for name in pairs(bad_connection_check) do
    build_filters[#build_filters + 1] = {filter = "name", name = name}
    build_filters[#build_filters + 1] = {filter = "ghost_name", name = name}
end
for _, event in pairs{ "on_built_entity", "on_robot_built_entity", "on_space_platform_built_entity",
    "script_raised_built", "script_raised_revive" } do
    script.on_event(defines.events[event], on_built_or_rotated, build_filters)
end
-- Rotation has no event-filter support in 2.1.24.
script.on_event(defines.events.on_player_rotated_entity, on_built_or_rotated)

--------------------------------------------------------------------------------
-- Threshold label on the selected valve and hotkeys

---@class ThresholdLabel
---@field object LuaRenderObject
---@field valve LuaEntity
---@field default number
---@field percent integer? Last value written to the label; absent in older saves.

---@param threshold number
local function rounded_percent(threshold)
    return math.floor(threshold * 100 + 0.5)
end

local on_label_tick
local label_tick_registered = false
local function update_label_listener()
    local needed = not not (storage.labels and next(storage.labels))
    if needed ~= label_tick_registered then
        script.on_event(defines.events.on_tick, needed and on_label_tick or nil)
        label_tick_registered = needed
    end
end

---@param player_index uint
local function remove_label(player_index)
    local labels = storage.labels
    local label = labels and labels[player_index]
    if not label then return false end
    label.object.destroy() -- safe on invalid objects
    labels[player_index] = nil
    return true
end

script.on_event(defines.events.on_selected_entity_changed, function(event)
    -- Replacing the last label does not require stopping and restarting the listener.
    local removed = remove_label(event.player_index)
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    local default = entity and entity.valid and valves[real_name(entity)]
    if not default then
        if removed then update_label_listener() end
        return
    end

    local percent = rounded_percent(entity.valve_threshold_override or default)
    storage.labels[event.player_index] = {
        valve = entity,
        default = default,
        percent = percent,
        object = rendering.draw_text{
            text = string.format("%d%%", percent),
            surface = entity.surface,
            target = entity,
            color = { 1, 1, 1, 0.8 },
            scale = 1.5,
            alignment = "center",
            vertical_alignment = "middle",
            players = { player },
        },
    }
    if not removed then update_label_listener() end
end)

script.on_event(defines.events.on_player_removed, function(event)
    if remove_label(event.player_index) then update_label_listener() end
end)

-- Poll for changes from other scripts, but do not rewrite an unchanged percentage.
on_label_tick = function()
    local removed = false
    for player_index, label in pairs(storage.labels) do
        if label.object.valid and label.valve.valid then
            local percent = rounded_percent(label.valve.valve_threshold_override or label.default)
            if percent ~= label.percent then
                label.object.text = string.format("%d%%", percent)
                label.percent = percent
            end
        else
            remove_label(player_index)
            removed = true
        end
    end
    if removed then update_label_listener() end
end

---@param event EventData.CustomInputEvent
---@param step number
local function change_threshold(event, step)
    local player = game.get_player(event.player_index)
    local entity = player and player.selected
    if not entity then return end
    local default = valves[real_name(entity)]
    if default == nil then return end
    if not default then
        player.create_local_flying_text{ text = { "valves.configuration-doesnt-support-thresholds" }, create_at_cursor = true }
        return
    end
    local threshold = (entity.valve_threshold_override or default) + step
    threshold = math.min(1, math.max(0, threshold))
    entity.valve_threshold_override = math.floor(threshold * 10 + 0.5) / 10
    entity.create_build_effect_smoke()
end

script.on_event("valves-threshold-plus", function(event) change_threshold(event, 0.1) end)
script.on_event("valves-threshold-minus", function(event) change_threshold(event, -0.1) end)

--------------------------------------------------------------------------------
-- Lifecycle

script.on_init(function()
    storage.labels = {}
    update_label_listener()
end)

script.on_load(update_label_listener)

script.on_configuration_changed(function(data)
    -- Fresh label state. rendering.clear() raises an error for a mod that is not active
    -- (a removed valves-lib), so clear the merged library's labels only while it is still loaded.
    rendering.clear(script.mod_name)
    if script.active_mods["valves-lib"] then rendering.clear("valves-lib") end
    storage.labels = {}
    update_label_listener()

    -- Most forces have no valves. Keep the original filtered search (and warning order)
    -- on surfaces where that force actually has one.
    local presence = {}
    for _, surface in pairs(game.surfaces) do
        local forces = {}
        presence[surface.index] = forces
        for _, valve in pairs(surface.find_entities_filtered{ name = valve_names }) do
            forces[valve.force_index] = true
        end
    end
    for _, force in pairs(game.forces) do
        local bad = find_bad_valves(force, presence)
        if #bad > 0 then
            force.print{ "valves.warn-all-found-extended", #bad }
            print_bad(force, bad)
            force.print{ "valves.warn-show-again" }
        end
    end
end)
