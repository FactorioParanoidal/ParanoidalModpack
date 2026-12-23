require "value_sensors.day_time"
require "value_sensors.evolution_factor"
require "value_sensors.season"
require "value_sensors.kill_count"
require "value_sensors.play_time"
require "value_sensors.player_locations"
require "value_sensors.pollution_around_player"
require "value_sensors.remote_sensor"
require "settingsGUI"
require "remote"

if not EvoUi then EvoUi = {} end

function EvoUi.mod_init()
    if not storage.settings then storage.settings = {} end
    if not storage.settings.update_delay then storage.settings.update_delay = 60 end

    for _, player in pairs(game.players) do
        EvoUi.create_player_globals(player)
        EvoUi.create_sensor_display(player)
    end
end

--[[
local function mod_update_0_4_205()
    -- 0.4.204 to 0.4.205: Factorio 0.15.22 introduced a bug wherein a
    -- GUI element with more than 4 characters in its name, which was
    -- shorter than the_mod_name + 4 characters, would get deleted on
    -- load. At this time, the EvoUi root element switched from
    -- gui.top.EvoUi to gui.top.EvoUi_root.
    --
    -- We need to clean up the leftovers for people updating EvoGUI
    -- from any other version of Factorio now.
    for _, player in pairs(game.players) do
        if player.gui.top.evoGUI then
            player.gui.top.evoGUI.destroy()
        end
    end
end
]]

function EvoUi.mod_update(data)
    if data.mod_changes then
        if data.mod_changes["EvoUi"] then

            EvoUi.mod_init()

            --mod_update_0_4_205()
        end

        EvoUi.validate_sensors()
    end
end

function EvoUi.on_gui_click(event)
    if string.starts_with(event.element.name, "EvoUi_settings_gui_") then
        EvoUi.on_settings_click(event)
    elseif event.element.name == "EvoUi_toggle_popup" then
        EvoUi.EvoUi_toggle_popup(event)
    elseif string.starts_with(event.element.name, "EvoUi_sensor_") then
        for _, sensor in pairs(EvoUi.value_sensors) do
            -- if the gui element name matches 'EvoUi_sensor_' + sensor_name, send it the on_click event.
            if sensor.settings_gui and string.starts_with(event.element.name, "EvoUi_sensor_" .. sensor.name .. "_") then
                sensor:on_click(event)
                break
            end
        end
    end
end

function EvoUi.validate_sensors()
    local active_mods = script.active_mods
    local retired = {}
    -- Optional built-in sensors may not exist at all in the new Lua session.
    if not active_mods.NightBrightness then retired.season = true end
    for name, sensor_data in pairs(storage.remote_sensors or {}) do
        if not active_mods[sensor_data.mod_name] then
            storage.remote_sensors[name] = nil
            retired["remote_sensor_" .. name] = true
        end
    end
    for i = #EvoUi.value_sensors, 1, -1 do
        local sensor = EvoUi.value_sensors[i]
        if sensor.mod_name and not active_mods[sensor.mod_name] then
            retired[sensor.name] = true
            table.remove(EvoUi.value_sensors, i)
        end
    end
    for name in pairs(retired) do EvoUi.retire_sensor(name, true) end
    if next(retired) or not storage.remote_registry_checked then
        -- An old save can have stale settings rows even if all providers are still active.
        for _, player in pairs(game.players) do EvoUi.refresh_settings_sensors(player) end
    end
    storage.remote_registry_checked = true
end

function EvoUi.retire_sensor(name, defer_refresh)
    for _, data in pairs(storage.EvoUi or {}) do
        if data.always_visible then data.always_visible[name] = nil end
        if data.in_popup then data.in_popup[name] = nil end
        if data.sensor_settings then data.sensor_settings[name] = nil end
    end
    for _, player in pairs(game.players) do
        local root = player.gui.top.EvoUi_root
        if root and root.valid and root.get_mod() == script.mod_name and root.sensor_flow then
            for _, flow in pairs(root.sensor_flow.children) do
                if flow[name] then flow[name].destroy() end
            end
        end
        local editor = player.gui.center[name .. "_settings"]
        if editor and editor.get_mod() == script.mod_name then editor.destroy() end
        if not defer_refresh then EvoUi.refresh_settings_sensors(player) end
    end
end


function EvoUi.new_player(event)
    local player = game.players[event.player_index]

    EvoUi.create_player_globals(player)
    EvoUi.create_sensor_display(player)
end


local function update_player(player, samples)
        local player_index = player.index
        local player_settings = storage.EvoUi[player.name]
        -- saves converted from SP with no username to MP won't raise EvoUi.new_player
        -- so we have to check here, as well.
        if not player_settings then
            EvoUi.new_player({player_index = player_index})
            player_settings = storage.EvoUi[player.name]
        else
            if not player_settings.sensor_settings or
               (script.active_mods.NightBrightness and not player_settings.sensor_settings.season) then
                -- Saves made before the season sensor: add its defaults without a version change.
                EvoUi.create_player_globals(player)
            end
            if not player.gui.top.EvoUi_root then
                EvoUi.create_sensor_display(player)
            end
        end

        local root = player.gui.top.EvoUi_root
        if not root or root.get_mod() ~= script.mod_name then return end
        local sensor_flow = root.sensor_flow
        EvoUi.update_av(player, sensor_flow.always_visible, samples)
        if player_settings.popup_open then
            EvoUi.update_ip(player, sensor_flow.in_popup, samples)
        end
end

function EvoUi.update_gui(event)
    -- The scheduled callback already applies the shared delay. Share readings
    -- only within this pass; a broken player window must not skip the next one.
    local samples = {}
    for _, player in pairs(game.connected_players) do
        local ok, err = pcall(update_player, player, samples)
        if not ok then EvoUi.report("update_player:"..player.index, err) end
    end
end


function EvoUi.create_player_globals(player)
    if not storage.EvoUi then storage.EvoUi = {} end
    if not storage.EvoUi[player.name] then storage.EvoUi[player.name] = {} end
    local player_settings = storage.EvoUi[player.name]

    if not player_settings.version then player_settings.version = "" end

    if not player_settings.always_visible then
        player_settings.always_visible = {
            ["evolution_factor"] = true,
            ["play_time"] = true,
            ["pollution_around_player"] = true,
        }
    end

    if not player_settings.in_popup then
        player_settings.in_popup = {
            ["day_time"] = true,
        }
    end

    if not player_settings.popup_open then player_settings.popup_open = false end

    if not player_settings.sensor_settings then
        player_settings.sensor_settings = {}
    end

    if not player_settings.sensor_settings['player_locations'] then
        player_settings.sensor_settings['player_locations'] = {
            ['show_player_index'] = false,
            ['show_position'] = false,
            ['show_surface'] = false,
            ['show_direction'] = true,
            ['show_offline'] = false,
        }
    elseif player_settings.sensor_settings['player_locations'].show_offline == nil then
        -- 0.4.3 new feature (783e3d68)
        player_settings.sensor_settings['player_locations'].show_offline = false
    end

    if not player_settings.sensor_settings['day_time'] then
        player_settings.sensor_settings['day_time'] = {
            ['show_day_number'] = false,
            ['minute_rounding'] = true,
        }
    end

    -- Paranoidal: the season sensor (NightBrightness) gets its options once, also in older saves;
    -- it is hidden by default (the player enables it in the EvoUI settings).
    if script.active_mods.NightBrightness and not player_settings.sensor_settings['season'] then
        player_settings.sensor_settings['season'] = {
            ['show_season_day'] = true,
            ['show_next'] = false,
            ['show_year'] = true,
            ['show_solar'] = true,
            ['show_light'] = false,
            ['show_effects'] = false,
        }
    end

    if not player_settings.sensor_settings['evolution_factor'] then
        player_settings.sensor_settings['evolution_factor'] = {
            ['extra_precision'] = false,
        }
    end

    if not player_settings.sensor_settings['play_time'] then
        player_settings.sensor_settings['play_time'] = {
            ['show_days'] = true,
            ['show_seconds'] = true,
        }
    end
end


function EvoUi.create_sensor_display(player)
    local root = player.gui.top.EvoUi_root
    if root and root.get_mod() ~= script.mod_name then return end
    local destroyed = false
    if root then
        player.gui.top.EvoUi_root.destroy()
        destroyed = true
    end

    if not root or destroyed then
        local root = player.gui.top.add{type="frame",
                                        name="EvoUi_root",
                                        direction="horizontal",
                                        style="EvoUi_outer_frame_no_border"}

        local action_buttons = root.add{type="flow",
                                        name="action_buttons",
                                        direction="vertical",
                                        style="EvoUi_cramped_flow_v"}
        action_buttons.add{type="button",
                           name="EvoUi_toggle_popup",
                           style="EvoUi_expando_closed"}
        if storage.EvoUi[player.name].popup_open then
            action_buttons.EvoUi_toggle_popup.style = "EvoUi_expando_open"
        end
        action_buttons.add{type="button",
                           name="EvoUi_settings_gui_settings_open",
                           style="EvoUi_settings"}

        local sensor_flow = root.add{type="flow",
                                     name="sensor_flow",
                                     direction="vertical",
                                     style="EvoUi_cramped_flow_v"}
        sensor_flow.add{type="flow",
                        name="always_visible",
                        direction="vertical",
                        style="EvoUi_cramped_flow_v"}
        sensor_flow.add{type="flow",
                        name="in_popup",
                        direction="vertical",
                        style="EvoUi_cramped_flow_v"}

        local unifier = remote.interfaces.GUI_Unifyer
        if unifier and unifier.evo_layout_changed then
            remote.call("GUI_Unifyer", "evo_layout_changed", player.index)
        end
    end
end


local function sensor_call(sensor, method, element, samples)
    local ok, err = pcall(sensor[method], sensor, element, samples)
    if not ok then EvoUi.report(sensor.name .. ":" .. method, err) end
    return ok
end

local function update_sensors(element, sensor_list, active_sensors, samples)
    for _, sensor in ipairs(sensor_list) do
        if active_sensors[sensor.name] then
            local updated = sensor_call(sensor, "create_ui", element)
                and sensor_call(sensor, "update_ui", element, samples)
            if not element.valid then return end
            -- Never present another surface's last successful reading as current.
            if not updated and element[sensor.name] then
                sensor_call(sensor, "delete_ui", element)
            end
        elseif element[sensor.name] then
            sensor_call(sensor, "delete_ui", element)
        end
    end
end


function EvoUi.update_av(player, element, samples)
    local always_visible = storage.EvoUi[player.name].always_visible
    update_sensors(element, EvoUi.value_sensors, always_visible, samples)
end


function EvoUi.update_ip(player, element, samples)
    if not storage.EvoUi[player.name].popup_open then return end

    local in_popup = storage.EvoUi[player.name].in_popup
    update_sensors(element, EvoUi.value_sensors, in_popup, samples)
end


function EvoUi.EvoUi_toggle_popup(event)
    local player = game.players[event.player_index]
    local player_settings = storage.EvoUi[player.name]

    local root = player.gui.top.EvoUi_root

    if player_settings.popup_open then
        -- close it
        player_settings.popup_open = false

        for _, childname in ipairs(root.sensor_flow.in_popup.children_names) do
            root.sensor_flow.in_popup[childname].destroy()
        end

        root.action_buttons.EvoUi_toggle_popup.style = "EvoUi_expando_closed"
    else
        -- open it
        player_settings.popup_open = true

        EvoUi.update_ip(player, root.sensor_flow.in_popup)
        root.action_buttons.EvoUi_toggle_popup.style = "EvoUi_expando_open"
    end
end
