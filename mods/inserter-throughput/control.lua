local mod_gui = require('mod-gui')
local get_mod_button_flow = mod_gui.get_button_flow
local mod_button_style = mod_gui.button_style

local migrations = require('migrations')

local calc = require('calc')
local lib = require('lib')
local get_stack_size = lib.get_stack_size
local format = string.format

local draw_text = rendering.draw_text
local text_color = {1, 1, 1}
local text_offset = {0.5, -0.5}

local stopwatch = require('stopwatch')
local stopwatch_tick = stopwatch.tick
local stopwatch_timeout = 3600 -- in ticks

-- COMPATIBILITY

local name_blacklist = {}

if script.active_mods['miniloader'] then
    local inserters = prototypes.get_entity_filtered{{filter = 'type', type = 'inserter'}}
    for name in pairs(inserters) do
        if string.find(name, 'miniloader', nil, true) then
            name_blacklist[name] = true
        end
    end
end

-- LOGIC

local function number_to_string_with_precision(number, precision)
    local result = tostring(number)
    if precision <= 0 then return result end
    local fraction = result:match('%.(%d+)$')
    if fraction and #fraction > precision then
        -- Carry across the decimal point even when the result isn't shorter until trimmed.
        local rounded = format('%.' .. math.min(precision, 99) .. 'f', number)
        rounded = rounded:gsub('0+$', ''):gsub('%.$', '')
        return rounded == '-0' and '0' or rounded
    end
    return result
end

local function get_inserter_prototype(inserter)
    return inserter.type == 'entity-ghost' and inserter.ghost_prototype or inserter.prototype
end

local function get_throughput(inserter, hand_size)
    local inserter_position = inserter.position
    local prototype = get_inserter_prototype(inserter)
    hand_size = hand_size or get_stack_size(inserter, prototype)
    
    local pickup_position = inserter.pickup_position
    local pickup_target = inserter.pickup_target
    if not pickup_target then
        pickup_target = inserter.surface.find_entities_filtered{
            position = pickup_position, limit = 1}[1]
    end
    local pickup_belt_speed
    if pickup_target then
        if pickup_target.type == 'entity-ghost' then
            pickup_belt_speed = pickup_target.ghost_prototype.belt_speed
        else
            pickup_belt_speed = pickup_target.prototype.belt_speed
        end
    end
    
    local drop_position = inserter.drop_position
    local drop_target = inserter.drop_target
    if not drop_target then
        drop_target = inserter.surface.find_entities_filtered{
            position = drop_position, limit = 1}[1]
    end
    local drop_belt_speed
    if drop_target then
        if drop_target.type == 'entity-ghost' then
            drop_belt_speed = drop_target.ghost_prototype.belt_speed
        else
            drop_belt_speed = drop_target.prototype.belt_speed
        end
    end
    
    local quality = inserter.quality
    local value = calc(
        prototype.get_inserter_rotation_speed(quality),
        prototype.get_inserter_extension_speed(quality),
        pickup_position.x - inserter_position.x,
        pickup_position.y - inserter_position.y,
        drop_position.x - inserter_position.x,
        drop_position.y - inserter_position.y,
        hand_size,
        pickup_belt_speed,
        drop_belt_speed
    )
    return value, hand_size
end

-- GUI

local function init_toggle_button(player)
    local top_gui = get_mod_button_flow(player)
    local toggle_element = top_gui['inserter-throughput-toggle']
    if not toggle_element then
        toggle_element = top_gui.add{
            type = 'sprite-button',
            name = 'inserter-throughput-toggle',
            tooltip = {'inserter-throughput.toggle-button-tooltip'},
            sprite = 'inserter-throughput-toggle-button',
            style = mod_button_style,
            auto_toggle = true,
        }
    end
    local player_settings = player.mod_settings
    toggle_element.visible = player_settings['inserter-throughput-show-toggle'].value
    toggle_element.toggled = player_settings['inserter-throughput-enabled'].value
end

local function clear_overlay(data)
    if data and data.text_object then data.text_object.destroy() end
    if data then data.text_object, data.entity, data.value, data.label = nil, nil, nil, nil end
end

local function overlay_text(label)
    return {'', '≈ ', label, {'per-second-suffix'}}
end

local function update_label(data, precision)
    local label = number_to_string_with_precision(data.value, precision)
    if data.label ~= label then
        data.text_object.text = overlay_text(label)
        data.label = label
    end
end

local function on_entity_selected(event)
    local player_index = event.player_index
    local player_settings = settings.get_player_settings(player_index)
    if not player_settings['inserter-throughput-enabled'].value then
        return
    end
    local player = game.get_player(player_index)
    if not (player and player.valid) then return end
    local current_entity = player.selected
    local global_player_data = storage.player_data
    local data = global_player_data[player_index]
    local text_object = data and data.text_object
    if current_entity and current_entity.valid then
        local entity_type = current_entity.type
        local entity_name = nil
        if entity_type == 'entity-ghost' then
            entity_type = current_entity.ghost_type
            entity_name = current_entity.ghost_name
        else
            entity_name = current_entity.name
        end
        if entity_type ~= 'inserter' or name_blacklist[entity_name] then
            current_entity = nil
        end
    else
        current_entity = nil
    end
    if not current_entity then return clear_overlay(data) end
    if not data then
        data = {}
        global_player_data[player_index] = data
    end
    local precision = player_settings['inserter-throughput-rounding-precision'].value
    data.value, data.hand_size = get_throughput(current_entity)
    if text_object and text_object.valid and data.entity == current_entity and text_object.surface == current_entity.surface then
        update_label(data, precision)
        if text_object.scale ~= player.display_scale then text_object.scale = player.display_scale end
        return
    end
    if text_object then text_object.destroy() end
    data.entity = current_entity
    data.label = number_to_string_with_precision(data.value, precision)
    data.text_object = draw_text{
        text = overlay_text(data.label),
        surface = current_entity.surface,
        target = current_entity,
        target_offset = text_offset,
        scale = player.display_scale,
        color = text_color,
        players = {player_index},
        scale_with_zoom = true,
        vertical_alignment = 'baseline',
    }
end

local function on_setting_changed(event)
    local name, index = event.setting, event.player_index
    if not index or (name ~= 'inserter-throughput-show-toggle' and name ~= 'inserter-throughput-enabled'
        and name ~= 'inserter-throughput-rounding-precision') then return end
    local player = game.get_player(index)
    if not (player and player.valid) then return end
    local data = storage.player_data[index]
    if name == 'inserter-throughput-rounding-precision' then
        -- A display-only update needn't read the inserter or either belt again.
        if not player.mod_settings['inserter-throughput-enabled'].value then return end
        if data and data.text_object and data.text_object.valid and data.entity == player.selected and data.value then
            update_label(data, player.mod_settings[name].value)
        else
            on_entity_selected(event)
        end
        return
    end
    local button = get_mod_button_flow(player)['inserter-throughput-toggle']
    local enabled = player.mod_settings[name].value
    if not button then
        init_toggle_button(player)
    elseif name == 'inserter-throughput-show-toggle' then
        button.visible = enabled
    else
        button.toggled = enabled
    end
    if name == 'inserter-throughput-enabled' then
        if enabled then on_entity_selected(event) else clear_overlay(data) end
    end
end

local function on_toggle(event)
    -- event.player_index   player who triggered the custom input
    local player_settings = settings.get_player_settings(event.player_index)
    local enabled_setting = player_settings['inserter-throughput-enabled']
    enabled_setting.value = not enabled_setting.value
    -- this will trigger on_setting_changed above
    player_settings['inserter-throughput-enabled'] = enabled_setting
end

local function on_gui_clicked(event)
    -- event.element        clicked element
    -- event.player_index   player who clicked
    -- event.button         mouse button
    -- event.alt            state of Alt key
    -- event.control        state of Ctrl key
    -- event.shift          state of Shift key
    if event.element.name == 'inserter-throughput-toggle' then
        on_toggle(event)
    end
end

-- COMMANDS

local update_tick_handler -- defined after on_tick

local function stopwatch_command(event)
    -- event.player_index   player who ran the command, if any
    -- event.parameter      the rest of the command string
    if not event.player_index then
        -- no player implies no ability to select the inserter
        -- so responding with the help text will inform them of this fact
        localised_print{'inserter-throughput.stopwatch-help'}
        return
    end
    local player = game.get_player(event.player_index)
    local inserter = player.selected
    if not inserter or inserter.type ~= 'inserter' or name_blacklist[inserter.name] then
        player.print{'inserter-throughput.stopwatch-help'}
        return
    end
    local entry = stopwatch.new(inserter)
    entry.player = player
    entry.entity_name = inserter.name
    entry.entity_position = inserter.position
    entry.entity_surface = inserter.surface.name
    entry.timeout_tick = event.tick + stopwatch_timeout
    if not storage.stopwatch then
        storage.stopwatch = {entry}
    else
        table.insert(storage.stopwatch, entry)
    end
    update_tick_handler()
end

commands.add_command(
    'it-stopwatch',
    {'', {'inserter-throughput.stopwatch-command-description'}, ' ', {'inserter-throughput.stopwatch-help'}},
    stopwatch_command)

local function stopwatch_results(player, entry)
    local result = stopwatch.get_throughput(entry)
    local precision = player.mod_settings['inserter-throughput-rounding-precision'].value
    local pos = entry.entity_position
    local message = {'',
        {'inserter-throughput.stopwatch-finished', {'inserter-throughput.inserter-at',
            entry.entity_name, pos.x, pos.y, entry.entity_surface}},
        '\n',
    }
    local n = #message + 1
    if not result.stable then
        message[n] = {'inserter-throughput.stopwatch-warning-not-max'}
        message[n + 1] = '\n'
        n = n + 2
    end
    message[n] = {'inserter-throughput.stopwatch-result',
        number_to_string_with_precision(result.throughput, precision),
        {'per-second-suffix'},
        result.items,
        result.ticks,
    }
    player.print(message)
end

-- EVENTS

local function init()
    if not storage.player_data then
        storage.player_data = {}
    end
    -- player_data[player_index] = table
    --      .text_object    the rendering system object showing the text
    for _, player in pairs(game.players) do
        init_toggle_button(player)
    end
end

local function on_player_joined_game(event)
    -- event.player_index   current player
    init_toggle_button(game.get_player(event.player_index))
end

-- Paranoidal: a removed player's text record is dropped (its render object is destroyed first).
local function on_player_removed(event)
    local data = storage.player_data and storage.player_data[event.player_index]
    if data then
        clear_overlay(data)
        storage.player_data[event.player_index] = nil
    end
end

-- Paranoidal: the throughput text is recomputed when the hovered inserter or its targets change while it is
-- hovered: rotation, pasted settings, positions changed by bobinserters. Only players that show a text
-- for this very entity are refreshed.
local function refresh_entity(entity)
    if not (entity and entity.valid) then
        return
    end
    local player_data = storage.player_data
    if not player_data then
        return
    end
    for player_index, data in pairs(player_data) do
        local text_object = data.text_object
        if text_object and text_object.valid then
            local player = game.get_player(player_index)
            if player and player.selected == entity then
                on_entity_selected({player_index = player_index})
            end
        end
    end
end

-- Research/effect changes belong to the hovered entity's force, not the viewer's.
local function refresh_force(force)
    for player_index, data in pairs(storage.player_data or {}) do
        local text_object = data.text_object
        if text_object and text_object.valid then
            local player = game.get_player(player_index)
            local entity = player and player.selected
            if entity and entity.valid and entity.force == force
                and (entity.type == 'inserter' or (entity.type == 'entity-ghost' and entity.ghost_type == 'inserter')) then
                local hand_size = get_stack_size(entity, get_inserter_prototype(entity))
                if hand_size ~= data.hand_size then
                    local precision = player.mod_settings['inserter-throughput-rounding-precision'].value
                    data.value, data.hand_size = get_throughput(entity, hand_size)
                    update_label(data, precision)
                end
            end
        end
    end
end

local function on_research_changed(event)
    refresh_force(event.research.force)
end

local function on_entity_rotated(event)
    refresh_entity(event.entity)
end

local function on_settings_pasted(event)
    refresh_entity(event.destination)
end

local function on_tick(event)
    local watches = storage.stopwatch
    if not watches then
        return
    end
    local tick = event.tick
    local n = #watches
    for i = n, 1, -1 do
        local entry = watches[i]
        local player = entry.player
        local inserter = entry.inserter
        local end_watch = false
        if not player.valid then -- they're gone, just stop wasting time
            end_watch = true
        elseif not inserter.valid then -- inserter is gone
            local pos = entry.entity_position
            player.print{'inserter-throughput.stopwatch-interrupted', {'inserter-throughput.inserter-at',
                entry.entity_name, pos.x, pos.y, entry.entity_surface}}
            end_watch = true
        elseif tick > entry.timeout_tick then
            local pos = entry.entity_position
            player.print{'inserter-throughput.stopwatch-timeout', {'inserter-throughput.inserter-at',
                entry.entity_name, pos.x, pos.y, entry.entity_surface}}
            end_watch = true
        else
            local finished, changed = stopwatch_tick(entry, tick)
            if finished then
                stopwatch_results(player, entry)
                end_watch = true
            elseif changed then
                entry.timeout_tick = tick + stopwatch_timeout
            end
        end
        if end_watch then
            watches[i] = watches[n]
            watches[n] = nil
            n = n - 1
        end
    end
    if n == 0 then
        storage.stopwatch = nil
        update_tick_handler()
    end
end

-- Paranoidal: on_tick is registered only while a stopwatch runs (storage.stopwatch is not nil).
-- The registration follows storage, so it is the same on every client and is restored in on_load.
update_tick_handler = function()
    if storage.stopwatch then
        script.on_event(defines.events.on_tick, on_tick)
    else
        script.on_event(defines.events.on_tick, nil)
    end
end

local function on_configuration_changed(event)
    -- event.old_version            old map version
    -- event.new_version            new map version
    -- event.mod_changes[mod_name]  only the ones that changed
    --      .old_version            old version of the mod
    --      .new_version            new version of the mod
    -- event.mod_startup_settings_changed
    -- event.migration_applied      if mod prototype migration was executed
    local versions = event.mod_changes['inserter-throughput']
    if versions and versions.old_version then
        local env = {
            init_toggle_button = init_toggle_button,
        }
        migrations(env, versions.old_version)
    end
end

script.on_event(defines.events.on_player_joined_game, on_player_joined_game)
script.on_event(defines.events.on_player_removed, on_player_removed)
script.on_event(defines.events.on_player_rotated_entity, on_entity_rotated)
script.on_event(defines.events.on_entity_settings_pasted, on_settings_pasted)
script.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, on_research_changed)
script.on_event(defines.events.on_technology_effects_reset, function(event) refresh_force(event.force) end)
script.on_event(defines.events.on_forces_merged, function(event) refresh_force(event.destination) end)
-- custom event of bobinserters (present only with that mod)
if defines.events.on_bobs_inserter_adjusted then
    script.on_event(defines.events.on_bobs_inserter_adjusted, on_entity_rotated)
end
script.on_event(defines.events.on_selected_entity_changed, on_entity_selected)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_setting_changed)
script.on_event(defines.events.on_gui_click, on_gui_clicked)
script.on_event('inserter-throughput-toggle', on_toggle)
script.on_init(init)
script.on_load(update_tick_handler)
script.on_configuration_changed(on_configuration_changed)
