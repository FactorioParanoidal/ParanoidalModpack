--[[ Copyright (c) 2022 npc_strider, ickputzdirwech
    * Original mod by npc_strider.
    * For direct use of code or graphics, credit is appreciated and encouraged. See LICENSE.txt for more information.
    * This mod may contain modified code sourced from base/core Factorio.
    * This mod has been modified by ickputzdirwech.
]]

local sync = require("scripts.on-player-created")
local equipment = require("scripts.equipment-switch")
local tree_killer_setup = require("scripts.environment-planner")
local events = defines.events

-- A player's grid overlay is independent of every other player and surface.
local function clear_grid(index)
    local lines = storage.shortcuts_grid and storage.shortcuts_grid[index]
    if not lines then return end
    storage.shortcuts_grid[index] = nil
    for _, id in pairs(lines) do
        local line = rendering.get_object_by_id(id)
        if line and line.valid then line.destroy() end
    end
end

local function draw_grid(player)
    local index = player.index
    storage.shortcuts_grid = storage.shortcuts_grid or {}
    if storage.shortcuts_grid[index] then
        clear_grid(index)
        player.set_shortcut_toggled("draw-grid", false)
        return
    end
    local options = settings.get_player_settings(player)
    local radius, step = options["grid-radius"].value, options["grid-step"].value
    local chunk = options["grid-chunk-size"].value
    local thin, thick = options["grid-line-width"].value, options["grid-chunk-line-width"].value
    local ground = options["grid-ground"].value == "ground"
    local x, y = math.floor(player.position.x), math.floor(player.position.y)
    if options["grid-chunk-align"].value == "chunk" then
        x, y = math.floor(x / chunk) * chunk, math.floor(y / chunk) * chunk
    end
    local major, minor = math.floor(radius / chunk), math.floor(radius / step)
    -- A major line need not be a multiple of the secondary spacing. Count
    -- overlaps once, including the origin, without iterating huge radii.
    local a, b = chunk, step
    while b ~= 0 do a, b = b, a % b end
    local overlap = math.floor(minor / (chunk / a))
    local count = (thick > 0 and 2 * major + 1 or 0) + (thin > 0 and 2 * (minor - overlap) or 0)
    if count > 8191 then player.print({"Shortcuts-ick.grid-too-large"}); return end
    local lines = {}
    local function line(from, to, width)
        local obj = rendering.draw_line{color={r=0,g=0,b=0,a=1}, width=width, from=from, to=to,
            surface=player.surface, players={player}, draw_on_ground=ground}
        lines[#lines+1] = obj.id
    end
    local function cross(offset, width)
        line({x+offset,y+radius}, {x+offset,y-radius}, width)
        line({x+radius,y+offset}, {x-radius,y+offset}, width)
    end
    if thick > 0 then
        for i = -major, major do cross(i * chunk, thick) end
    end
    if thin > 0 and minor > overlap then
        for i = -minor, minor do
            if i * step % chunk ~= 0 then cross(i * step, thin) end
        end
    end
    if #lines > 0 then storage.shortcuts_grid[index] = lines end
    player.set_shortcut_toggled("draw-grid", #lines > 0)
end

script.on_event(events.on_player_changed_surface, function(event)
    clear_grid(event.player_index)
    local player = game.get_player(event.player_index)
    if player and settings.startup["draw-grid"].value then player.set_shortcut_toggled("draw-grid", false) end
end)

-- Artillery overlays are indexed by object registration, not by position.
-- A ghost, its revival and a clone on another surface are different targets.
local artillery_mode = settings.startup["artillery-toggle"].value
local artillery_enabled = artillery_mode ~= "disabled"
local function is_artillery(entity)
    if not (entity and entity.valid) then return false end
    local kind = entity.type == "entity-ghost" and entity.ghost_type or entity.type
    return (kind == "artillery-turret" or kind == "artillery-wagon")
        and (artillery_mode == "both" or artillery_mode == kind)
end

local function artillery_icon(entity)
    if not artillery_enabled or not is_artillery(entity) then return end
    local icons = storage.shortcuts_artillery
    if entity.artillery_auto_targeting and not (icons and next(icons)) then return end
    icons = icons or {}
    storage.shortcuts_artillery = icons
    local id = script.register_on_object_destroyed(entity)
    local icon = icons[id]
    if entity.artillery_auto_targeting then
        if icon and icon.valid then icon.destroy() end
        icons[id] = nil
    elseif icon and icon.valid then
        icon.forces = {entity.force}
    else
        icons[id] = rendering.draw_sprite{sprite="tooltip-category-effect", tint={r=1},
            render_layer="entity-info-icon-above", target=entity, surface=entity.surface, forces={entity.force}}
    end
end

local function refresh_artillery(event)
    artillery_icon(event.destination or event.entity)
end

if artillery_enabled then
    local filters = {{filter="type", type="artillery-turret"}, {filter="type", type="artillery-wagon"},
        {filter="ghost_type", type="artillery-turret"}, {filter="ghost_type", type="artillery-wagon"}}
    for _, event in ipairs({events.on_robot_built_entity, events.on_built_entity, events.on_space_platform_built_entity,
        events.script_raised_built, events.script_raised_revive, events.on_entity_cloned}) do
        script.on_event(event, refresh_artillery, filters)
    end
    script.on_event(events.on_entity_settings_pasted, refresh_artillery)
    script.on_event(events.on_player_selected_area, function(event)
        if event.item ~= "artillery-jammer-tool" then return end
        local player = game.get_player(event.player_index)
        if not (player and player.is_shortcut_available("artillery-jammer-tool")) then return end
        local enabled, disabled = 0, 0
        for _, entity in ipairs(event.entities) do
            if is_artillery(entity) and entity.force == player.force and entity.surface == event.surface then
                entity.artillery_auto_targeting = not entity.artillery_auto_targeting
                if entity.artillery_auto_targeting then enabled = enabled + 1 else disabled = disabled + 1 end
                artillery_icon(entity)
            end
        end
        if game.is_multiplayer() and enabled + disabled > 0 then
            local name = player.name ~= "" and player.name or ("#" .. player.index)
            player.force.print({"Shortcuts-ick.artillery-result", name, event.surface.name, enabled, disabled})
        end
    end)
end

-- Losing a vehicle to destruction does not raise on_player_driving_changed_state.
local function forget_seat(index)
    local id = storage.shortcut_seats and storage.shortcut_seats[index]
    if not id then return end
    local riders = storage.shortcut_vehicles[id]
    if riders then
        riders[index] = nil
        if not next(riders) then storage.shortcut_vehicles[id] = nil end
    end
    storage.shortcut_seats[index] = nil
end

local function track_seat(player)
    forget_seat(player.index)
    local vehicle = player.vehicle
    if vehicle and vehicle.valid then
        local id = script.register_on_object_destroyed(vehicle)
        storage.shortcut_seats = storage.shortcut_seats or {}
        storage.shortcut_vehicles = storage.shortcut_vehicles or {}
        local riders = storage.shortcut_vehicles[id] or {}
        storage.shortcut_seats[player.index] = id
        storage.shortcut_vehicles[id] = riders
        riders[player.index] = true
    end
end

local function changed_seat(player)
    track_seat(player)
    sync.vehicle(player)
end

script.on_event(events.on_object_destroyed, function(event)
    local id = event.registration_number
    if event.type == defines.target_type.equipment then
        if storage.shortcuts_charge then storage.shortcuts_charge[id] = nil end
        return
    end
    if event.type ~= defines.target_type.entity then return end
    local icons = storage.shortcuts_artillery
    if icons and icons[id] then
        if icons[id].valid then icons[id].destroy() end
        icons[id] = nil
    end
    local riders = storage.shortcut_vehicles and storage.shortcut_vehicles[id]
    if not riders then return end
    storage.shortcut_vehicles[id] = nil
    for index in pairs(riders) do
        if storage.shortcut_seats[index] == id then
            storage.shortcut_seats[index] = nil
            local player = game.get_player(index)
            if player then changed_seat(player) end
        end
    end
end)

local function sync_player(player)
    sync.all(player) -- includes vehicle shortcuts
    track_seat(player)
    if not settings.startup["minimap"].value then return end
    local map = remote.interfaces["more-minimap-autohide-017"]
    if map and map.get_preference then
        local preference = remote.call("more-minimap-autohide-017", "get_preference", player.index)
        if preference ~= nil then player.set_shortcut_toggled("minimap", preference) end
    end
end

script.on_event({events.on_player_created, events.on_player_joined_game,
    events.on_player_respawned, events.on_player_controller_changed, events.on_player_changed_force}, function(event)
    local player = game.get_player(event.player_index)
    if player and player.valid then sync_player(player) end
end)

script.on_event(events.on_player_toggled_map_editor, function(event)
    sync.all(game.get_player(event.player_index))
end)

script.on_event(events.on_player_driving_changed_state, function(event)
    local player = game.get_player(event.player_index)
    if player then changed_seat(player) end
end)

script.on_event(events.on_player_removed, function(event)
    forget_seat(event.player_index)
    clear_grid(event.player_index)
end)

local function sync_rider(rider)
    if not (rider and rider.valid) then return end
    local player = rider.is_player() and rider or rider.player
    if player and player.valid then sync.vehicle(player) end
end

local function sync_train(train)
    if not (train and train.valid) then return end
    for _, player in ipairs(train.passengers) do sync.vehicle(player) end
end

if settings.startup["train-mode-toggle"].value then
    local state = defines.train_state
    script.on_event({events.on_train_changed_state, events.on_train_created}, function(event)
        if not (storage.shortcut_seats and next(storage.shortcut_seats)) then return end
        local train = event.train
        if train and train.valid and (not event.old_state or train.manual_mode
            or event.old_state == state.manual_control or event.old_state == state.manual_control_stop) then
            sync_train(train)
        end
    end)
end

local function sync_occupants(vehicle)
    if not (vehicle and vehicle.valid) then return end
    if vehicle.type == "car" or vehicle.type == "spider-vehicle" then
        sync_rider(vehicle.get_driver())
        sync_rider(vehicle.get_passenger())
    elseif vehicle.train then
        -- Each rider reads their own carriage's logistics and the shared train mode.
        sync_train(vehicle.train)
    end
end

script.on_event(events.on_gui_closed, function(event)
    local entity = event.entity
    if entity and entity.valid then
        sync_occupants(entity)
        artillery_icon(entity)
    end
    if event.gui_type == defines.gui_type.controller or event.gui_type == defines.gui_type.logistic then
        local player = game.get_player(event.player_index)
        if player then sync.personal(player) end
    end
end)

local function vehicle_action(player, name)
    local vehicle = player.vehicle
    if not (vehicle and vehicle.valid and player.driving) then return end
    if vehicle.force ~= player.force and not vehicle.force.get_friend(player.force) then return end
    local kind, train = vehicle.type, vehicle.train
    if kind ~= "car" and kind ~= "spider-vehicle" and not train then return end
    if name == "train-mode-toggle" then
        if not (train and train.valid) then return end
        local group = player.permission_group
        if group and not group.allows_action(defines.input_action.set_train_stopped) then return end
        train.manual_mode = not train.manual_mode
    elseif name == "driver-is-gunner" then
        if kind ~= "car" and kind ~= "spider-vehicle" then return end
        vehicle.driver_is_gunner = not vehicle.driver_is_gunner
    elseif name == "vehicle-logistics-while-moving" then
        if not vehicle.grid then return end
        vehicle.enable_logistics_while_moving = not vehicle.enable_logistics_while_moving
    elseif name == "vehicle-logistic-requests" or name == "vehicle-trash-not-requested" then
        local point = vehicle.get_requester_point()
        if not (point and point.valid) then return end
        local field = name == "vehicle-logistic-requests" and "enabled" or "trash_not_requested"
        point[field] = not point[field]
    elseif kind == "spider-vehicle" then
        local params = vehicle.vehicle_automatic_targeting_parameters
        local field = name == "targeting-with-gunner" and "auto_target_with_gunner" or "auto_target_without_gunner"
        params[field] = not params[field]
        vehicle.vehicle_automatic_targeting_parameters = params
    end
    sync_occupants(vehicle)
end

-- Player-inventory events can also be raised while arranging vehicle equipment.
-- Observe the worn armor only. Changing a controller must not reactivate it.
script.on_event({events.on_player_armor_inventory_changed, events.on_player_placed_equipment,
    events.on_player_removed_equipment}, function(event)
    local player = game.get_player(event.player_index)
    if player then sync.equipment(player) end
end)
script.on_event(events.on_runtime_mod_setting_changed, equipment.prepare)

local function toggle_light(player)
    local character = player.character
    if not (character and character.valid) then player.print({"Shortcuts-ick.no-character"}); return end
    if character.is_flashlight_enabled() then character.disable_flashlight() else character.enable_flashlight() end
    player.set_shortcut_toggled("flashlight-toggle", character.is_flashlight_enabled())
end

local function signal_flare(player)
    if not settings.global["disable-flare"].value then player.print({"Shortcuts-ick.flare-disabled"}); return end
    local pos, surface = player.physical_position, player.physical_surface
    local gps = ("[gps=%d,%d,%s]"):format(math.floor(pos.x+0.5), math.floor(pos.y+0.5), surface.name)
    local suffix = player.name ~= "" and " " .. player.name or ""
    player.force.print({"", "[img=utility/danger_icon] [color=1,0.1,0.1]", {"entity-name.character"}, suffix .. " " .. gps .. "[/color]"})
end

local function big_zoom(player)
    if not settings.global["disable-zoom"].value then player.print({"Shortcuts-ick.zoom-disabled"}); return end
    local zoom = settings.get_player_settings(player)["zoom-level"].value
    if player.controller_type ~= defines.controllers.character then player.zoom = zoom; return end
    -- Keep the local character controller's furthest game view in sync with
    -- the requested zoom without resetting the limits of other controllers.
    local limits = player.zoom_limits
    limits.furthest, limits.furthest_game_view = nil, nil
    player.zoom_limits = limits
    player.zoom = zoom
    if player.zoom > zoom * 1.001 then
        limits.furthest, limits.furthest_game_view = {zoom=zoom}, {zoom=zoom}
        player.zoom_limits = limits
        player.zoom = zoom
    end
end

local function toggle_minimap(player)
    local map = remote.interfaces["more-minimap-autohide-017"]
    if map and map.toggle_preference then
        local value = remote.call("more-minimap-autohide-017", "toggle_preference", player.index)
        if value ~= nil then player.set_shortcut_toggled("minimap", value) end
    else
        player.minimap_enabled = not player.minimap_enabled
        player.set_shortcut_toggled("minimap", player.minimap_enabled)
    end
end

local function give_item(player, name)
    if not (prototypes.item[name] and player.cursor_stack and player.clear_cursor()) then return false end
    local cursor = player.cursor_stack
    return cursor and cursor.valid and not cursor.valid_for_read and not player.cursor_record and cursor.set_stack{name=name} or false
end

local actions = {
    ["flashlight-toggle"] = toggle_light,
    ["signal-flare"] = signal_flare,
    ["draw-grid"] = draw_grid,
    ["big-zoom"] = big_zoom,
    ["minimap"] = toggle_minimap,
    ["tree-killer"] = tree_killer_setup,
    ["artillery-jammer-tool"] = give_item,
    ["rail-block-visualization-toggle"] = function(player, name)
        local view = player.game_view_settings
        view.show_rail_block_visualisation = not view.show_rail_block_visualisation
        player.set_shortcut_toggled(name, view.show_rail_block_visualisation)
    end,
    ["player-trash-not-requested"] = function(player)
        local point = (player.character or player).get_requester_point()
        if point and point.valid then point.trash_not_requested = not point.trash_not_requested end
        sync.personal(player)
    end,
}
for _, name in ipairs({"belt-immunity-equipment", "night-vision-equipment", "active-defense-equipment"}) do
    actions[name] = equipment.toggle
end
for _, name in ipairs({"driver-is-gunner", "vehicle-logistics-while-moving", "vehicle-logistic-requests",
    "vehicle-trash-not-requested", "targeting-with-gunner", "targeting-without-gunner", "train-mode-toggle"}) do
    actions[name] = vehicle_action
end

local function dispatch(event)
    local name = event.prototype_name or event.input_name
    local action = actions[name]
    local shortcut = prototypes.shortcut[name]
    if not action or not shortcut or shortcut.action ~= "lua" then return false end
    local player = game.get_player(event.player_index)
    if not player then return false end
    if action == vehicle_action then sync.vehicle(player) end
    if action == equipment.toggle then
        -- Availability is derived from this snapshot. No changes to the grid
        -- occur between the check and the switch.
        local grid, active = sync.equipment(player)
        if not player.is_shortcut_available(name) then return false end
        return equipment.toggle(player, name, grid, active)
    end
    if not player.is_shortcut_available(name) then return false end
    return action(player, name)
end
script.on_event(events.on_lua_shortcut, dispatch)
for name in pairs(actions) do
    local shortcut = prototypes.shortcut[name]
    if prototypes.custom_input[name] and shortcut and shortcut.action == "lua" then script.on_event(name, dispatch) end
end

remote.add_interface("Shortcuts-ick", {
    give_environment_planner = function(index)
        return dispatch{player_index=index, prototype_name="tree-killer"}
    end,
    on_character_swapped = function(data)
        local character = data.new_character
        if character and character.valid and character.player then sync_player(character.player) end
    end,
    refresh_train = sync_train,
    on_lua_shortcut = dispatch,
})

local function initialize()
    -- Shortcut UI initialization must not reset all forces' technology effects,
    -- which would also erase other mods' recipe and modifier changes.
    storage.shortcuts_grid = storage.shortcuts_grid or {}
    storage.shortcut_seats, storage.shortcut_vehicles = {}, {}
    storage.shortcuts_artillery = {}
    storage.shortcuts_armor, storage.shortcuts_jetpack, storage.toggle_rail = nil, nil, nil
    for _, player in pairs(game.players) do
        sync_player(player)
        if not settings.startup["draw-grid"].value then clear_grid(player.index) end
    end
    -- Adopt existing markers once. A normal build or GUI close never scans all renderings.
    for _, obj in pairs(rendering.get_all_objects(script.mod_name)) do
        if obj.valid and obj.type == "sprite" and obj.sprite == "tooltip-category-effect" then
            local entity = obj.target and obj.target.entity
            if artillery_enabled and is_artillery(entity) and not entity.artillery_auto_targeting then
                local id = script.register_on_object_destroyed(entity)
                if storage.shortcuts_artillery[id] then obj.destroy()
                else storage.shortcuts_artillery[id] = obj; obj.forces = {entity.force} end
            else
                obj.destroy()
            end
        end
    end
end
script.on_init(initialize)
script.on_configuration_changed(initialize)
