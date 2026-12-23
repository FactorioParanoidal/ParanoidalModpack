if not EvoUi then EvoUi = {} end

local function toggle_always_visible(event)
    local player = game.players[event.player_index]

    local always_visible = storage.EvoUi[player.name].always_visible
    local sensor_name = event.element.name:sub(23,-1)
    if event.element.state then
        always_visible[sensor_name] = true
    else
        always_visible[sensor_name] = nil
    end
end


local function toggle_in_popup(event)
    local player = game.players[event.player_index]

    local in_popup = storage.EvoUi[player.name].in_popup
    local sensor_name = event.element.name:sub(23,-1)
    if event.element.state then
        in_popup[sensor_name] = true
    else
        in_popup[sensor_name] = nil
    end
end


local function settings_root(player)
    local root = player.gui.center.EvoUi_settingsGUI
    if root and root.valid and root.get_mod() == script.mod_name then return root end
end

local function trigger_settings_gui(event)
    local player = game.players[event.player_index]

    local sensor_name = event.element.name:sub(41,-1)
    local sensor = ValueSensor.get_by_name(sensor_name)
    if sensor == nil then
        error({"err_settings_whatsensor", "trigger_settings_gui"})
        return
    end

    if sensor.settings_gui == nil then
        error({"err_settings_whatsettings", "trigger_settings_gui"})
        return
    end

    local root = settings_root(player)
    if not root or player.gui.center[sensor:settings_root_name()] then return end
    local field = root.core_settings.update_freq_flow.textfield
    local draft = {delay_text = field.text, initial_update_delay = field.tags.initial_update_delay}
    sensor:settings_gui(event.player_index)
    local editor = player.gui.center[sensor:settings_root_name()]
    if editor and editor.get_mod() == script.mod_name then
        -- GUI tags belong to this player and survive a save during editing.
        editor.tags = draft
        root.destroy()
    end
end


local function add_sensor_table_row(table, sensor, always_visible, in_popup)
    local sensor_always_visible = always_visible[sensor.name] ~= nil
    local sensor_in_popup = in_popup[sensor.name] ~= nil

    table.add{type="label", caption=sensor.display_name}
    table.add{type="checkbox", name="EvoUi_settings_gui_av_"..sensor.name,
        caption={"settings_always_visible"}, state=sensor_always_visible}
    table.add{type="checkbox", name="EvoUi_settings_gui_ip_"..sensor.name,
        caption={"settings_in_popup"}, state=sensor_in_popup}
    if sensor.settings_gui ~= nil then
        local button_name = "EvoUi_settings_gui_trigger_settings_gui_"..sensor.name
        table.add{type="button", name=button_name,
            style="EvoUi_settings"}
    else
        table.add{type="flow"} -- empty, but there has to be _something_ there.
    end
end

function EvoUi.refresh_settings_sensors(player)
    local root = settings_root(player)
    local player_data = storage.EvoUi and storage.EvoUi[player.name]
    if not (root and root.valid and player_data) then return end
    local sensor_table = root.sensors_frame.table
    sensor_table.clear()
    for _, sensor in ipairs(EvoUi.value_sensors) do
        add_sensor_table_row(sensor_table, sensor, player_data.always_visible, player_data.in_popup)
    end
end

function EvoUi.on_settings_click(event)
    if event.element.name == "EvoUi_settings_gui_settings_open" then
        EvoUi.EvoUi_settings(event)
    elseif event.element.name == "EvoUi_settings_gui_settings_close" then
        EvoUi.EvoUi_settings_close(event)
    elseif string.starts_with(event.element.name, "EvoUi_settings_gui_trigger_settings_gui_") then
        trigger_settings_gui(event)
    elseif string.starts_with(event.element.name, "EvoUi_settings_gui_av_") then
        toggle_always_visible(event)
    elseif string.starts_with(event.element.name, "EvoUi_settings_gui_ip_") then
        toggle_in_popup(event)
    end
end


function EvoUi.EvoUi_settings(event)
    local player = game.players[event.player_index]
    if player.gui.center.EvoUi_settingsGUI then
        if not event.draft and settings_root(player) then EvoUi.EvoUi_settings_close(event) end
        return
    end
    for _, sensor in ipairs(EvoUi.value_sensors) do
        if sensor.settings_gui and player.gui.center[sensor:settings_root_name()] then return end
    end

    EvoUi.create_player_globals(player)

    local root = player.gui.center.add{type="frame",
                                       direction="vertical",
                                       name="EvoUi_settingsGUI",
                                       caption={"settings_title"}}

    local core_settings = root.add{type="frame",
                                   name="core_settings",
                                   caption={"settings.core_settings.title"},
                                   direction="vertical",
                                   style="bordered_frame"}

    local update_freq_flow = core_settings.add{type="flow", name="update_freq_flow", direction="horizontal"}
    update_freq_flow.add{type="label", caption={"settings.core_settings.update_freq_left"}}
    local draft = event.draft or {}
    local delay = draft.initial_update_delay or EvoUi.update_delay()
    update_freq_flow.add{type="textfield", name="textfield", style="short_number_textfield",
                         text=draft.delay_text or tostring(delay), tags={initial_update_delay=delay},
                         tooltip={"settings.core_settings.delay_hint"}}
    update_freq_flow.add{type="label", caption={"settings.core_settings.update_freq_right"}}

    local sensors_frame = root.add{type="frame",
                                   name="sensors_frame",
                                   caption={"settings.sensors_frame.title"},
                                   direction="vertical",
                                   style="bordered_frame"}

    sensors_frame.add{type="table", name="table", column_count=4}
    EvoUi.refresh_settings_sensors(player)

    local buttons = root.add{type="flow", name="buttons", direction="horizontal"}
    buttons.add{type="button", name="EvoUi_settings_gui_settings_close", caption={"settings_close"}}
end


function EvoUi.EvoUi_settings_close(event)
    local player = game.players[event.player_index]

    local root = settings_root(player)
    if not root then return end
    local field = root.core_settings.update_freq_flow.textfield
    local initial = field.tags.initial_update_delay
    local requested, current = tonumber(field.text), EvoUi.update_delay()
    if not (requested and requested > -math.huge and requested < math.huge) then
        player.print({"settings.core_settings.invalid_delay"})
        field.focus()
        field.select_all()
        return
    end
    if initial ~= nil and requested ~= initial and requested ~= current then
        if current ~= initial then
            player.print({"settings.core_settings.delay_conflict", current})
            field.tags = {initial_update_delay = current}
            field.text = tostring(current)
            field.focus()
            field.select_all()
            return
        end
        storage.settings = storage.settings or {}
        storage.settings.update_delay = requested
        EvoUi.update_interval()
    end
    root.destroy()
end
