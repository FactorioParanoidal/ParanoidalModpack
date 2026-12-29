local mod_gui = require('mod-gui')
local get_mod_button_flow = mod_gui.get_button_flow
local mod_button_style = mod_gui.button_style


local calc = require('calc')
local lib = require('lib')
local estimated_hand = lib.estimated_hand
local format = string.format

local draw_text = rendering.draw_text
local text_color = {1, 1, 1}
local text_offset = {0.5, -0.5}

local stopwatch = require('stopwatch')
local stopwatch_tick = stopwatch.tick
local stopwatch_timeout = 3600 -- in ticks

-- COMPATIBILITY

local name_blacklist

if script.active_mods['miniloader'] then
    name_blacklist = {}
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

local function get_throughput(inserter, prototype, kind)
    local inserter_position = inserter.position
    local hand_size = estimated_hand(inserter, prototype, kind)
    local pickup_position, drop_position = inserter.pickup_position, inserter.drop_position
    local pickup_target, drop_target = inserter.pickup_target, inserter.drop_target
    local pickup_belt_speed = lib.belt_speed(inserter, pickup_target, pickup_position)
    local drop_belt_speed
    -- Custom arms can use the same target or the same unresolved point for both ends.
    if pickup_target == drop_target and ((pickup_target and pickup_target.valid) or
        (pickup_position.x == drop_position.x and pickup_position.y == drop_position.y)) then
        drop_belt_speed = pickup_belt_speed
    else
        drop_belt_speed = lib.belt_speed(inserter, drop_target, drop_position)
    end
    local drop_stack = 1
    local max_stack = drop_belt_speed and prototype.inserter_max_belt_stack_size
    if max_stack and max_stack > 1 then
        drop_stack = math.min(max_stack, 1 + inserter.force.belt_stack_size_bonus)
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
        drop_belt_speed,
        drop_stack
    )
    return value, hand_size
end

-- GUI

local function init_toggle_button(player)
    local top_gui = get_mod_button_flow(player)
    local toggle_element = top_gui['inserter-throughput-toggle']
    if toggle_element then
        local owner = toggle_element.get_mod()
        -- Old GUI_Unifyer proxies cannot deliver clicks as this mod's own button.
        if owner == 'GUI_Unifyer' then
            toggle_element.destroy()
            toggle_element = nil
        elseif owner ~= script.mod_name then
            return
        end
    end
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
    if toggle_element.auto_toggle then
        toggle_element.toggled = player_settings['inserter-throughput-enabled'].value
    end
end

-- A circuit limit or the belt under the arm can change without an inserter
-- event. Sample only live overlays, never the map or all built/removed belts.
local viewers, refresh_visible = {}, nil
local function watch(index, value)
    if viewers[index] == value then return end
    local was_empty = value ~= nil and next(viewers) == nil
    viewers[index] = value
    local empty = value == nil and next(viewers) == nil
    if empty ~= was_empty then script.on_nth_tick(60, not empty and refresh_visible or nil) end
end

local function clear_overlay(data, index)
    watch(index, nil)
    if data and data.text_object then data.text_object.destroy() end
    if data then data.text_object, data.entity, data.value, data.label, data.hand_size = nil, nil, nil, nil, nil end
end

local function overlay_text(label)
    return {'', '≈ ', label, {'per-second-suffix'}}
end

-- Repeated samples still read the live hand, belts and quality. Reuse just the
-- last formatted estimate, not the sample or any per-player game state.
local last_value, last_precision, last_label
local function estimate_label(value, precision)
    if last_value ~= value or last_precision ~= precision then
        last_label = number_to_string_with_precision(value, precision)
        last_value, last_precision = value, precision
    end
    return last_label
end

local function update_label(data, precision)
    local label = estimate_label(data.value, precision)
    if data.label ~= label then
        data.text_object.text = overlay_text(label)
        data.label = label
    end
end

local function refresh_selection(player_index, player)
    local global_player_data = storage.player_data
    if not global_player_data then return end
    local data = global_player_data[player_index]
    player = player or game.get_player(player_index)
    if not (player and player.valid and player.connected) then return clear_overlay(data, player_index) end
    local player_settings = player.mod_settings
    if not player_settings['inserter-throughput-enabled'].value then return clear_overlay(data, player_index) end
    local current_entity = player.selected
    local text_object = data and data.text_object
    if not (current_entity and current_entity.valid) then return clear_overlay(data, player_index) end
    local kind = current_entity.type
    local ghost = kind == 'entity-ghost'
    if (ghost and current_entity.ghost_type or kind) ~= 'inserter' then return clear_overlay(data, player_index) end
    if name_blacklist and name_blacklist[ghost and current_entity.ghost_name or current_entity.name] then
        return clear_overlay(data, player_index)
    end
    watch(player_index, true)
    local prototype = ghost and current_entity.ghost_prototype or current_entity.prototype
    if not data then
        data = {}
        global_player_data[player_index] = data
    end
    local precision = player_settings['inserter-throughput-rounding-precision'].value
    data.value, data.hand_size = get_throughput(current_entity, prototype, kind)
    local surface, scale = current_entity.surface, player.display_scale
    if text_object and text_object.valid and data.entity == current_entity and text_object.surface == surface then
        update_label(data, precision)
        if text_object.scale ~= scale then text_object.scale = scale end
        return
    end
    if text_object then text_object.destroy() end
    data.entity = current_entity
    data.label = estimate_label(data.value, precision)
    data.text_object = draw_text{
        text = overlay_text(data.label),
        surface = surface,
        target = {entity = current_entity, offset = text_offset},
        scale = scale,
        color = text_color,
        players = {player_index},
        scale_with_zoom = true,
        vertical_alignment = 'baseline',
    }
end

refresh_visible = function()
    for index in pairs(viewers) do refresh_selection(index) end
end

local function on_entity_selected(event)
    refresh_selection(event.player_index)
end

local function on_scale_changed(event)
    local data = storage.player_data[event.player_index]
    local text = data and data.text_object
    if not (text and text.valid) then return end
    local player = game.get_player(event.player_index)
    if player and player.valid then text.scale = player.display_scale end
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
            refresh_selection(index, player)
        end
        return
    end
    init_toggle_button(player)
    if name == 'inserter-throughput-enabled' then
        if player.mod_settings[name].value then refresh_selection(index, player) else clear_overlay(data, index) end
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
    if event.element.valid and event.element.name == 'inserter-throughput-toggle' and event.element.get_mod() == script.mod_name then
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
    if not player then return end
    local inserter = player.selected
    if not inserter or inserter.type ~= 'inserter' or (name_blacklist and name_blacklist[inserter.name]) then
        player.print{'inserter-throughput.stopwatch-help'}
        return
    end
    local entry = stopwatch.new(inserter)
    entry.player = player
    entry.entity_name = inserter.name
    entry.entity_position = inserter.position
    entry.entity_surface = inserter.surface.name
    entry.timeout_tick = event.tick + stopwatch_timeout
    local watches = storage.stopwatch
    if not watches then
        storage.stopwatch = {entry}
        update_tick_handler()
        return
    end
    for i = 1, #watches do
        if watches[i].player == player and watches[i].inserter == inserter then
            watches[i] = entry -- repeat command restarts this measurement
            return
        end
    end
    watches[#watches + 1] = entry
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
        refresh_selection(player.index, player)
    end
    update_tick_handler()
end

local function on_player_joined_game(event)
    local player = game.get_player(event.player_index)
    if player then
        init_toggle_button(player)
        refresh_selection(player.index, player)
    end
end

-- Paranoidal: a removed player's text record is dropped (its render object is destroyed first).
local function on_player_removed(event)
    local data = storage.player_data and storage.player_data[event.player_index]
    clear_overlay(data, event.player_index)
    if data then storage.player_data[event.player_index] = nil end
end

-- Paranoidal: the throughput text is recomputed when the hovered inserter or its targets change while it is
-- hovered: rotation, pasted settings, positions changed by bobinserters. Only players that show a text
-- for this very entity are refreshed.
local function refresh_entity(entity)
    if not (entity and entity.valid) then
        return
    end
    for index in pairs(viewers) do
        local data = storage.player_data[index]
        if data and data.entity == entity then refresh_selection(index) end
    end
end

-- Research/effect changes belong to the hovered entity's force, not the viewer's.
local function refresh_force(force)
    for index in pairs(viewers) do
        local data = storage.player_data[index]
        local entity = data and data.entity
        if entity and entity.valid and entity.force == force then refresh_selection(index) end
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
        if not player.valid or not player.connected then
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

script.on_event(defines.events.on_player_joined_game, on_player_joined_game)
script.on_event({defines.events.on_player_removed, defines.events.on_player_left_game}, on_player_removed)
script.on_event({defines.events.on_player_rotated_entity, defines.events.on_player_flipped_entity,
    defines.events.on_gui_closed, defines.events.script_raised_teleported}, on_entity_rotated)
script.on_event(defines.events.on_entity_settings_pasted, on_settings_pasted)
script.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, on_research_changed)
script.on_event(defines.events.on_technology_effects_reset, function(event) refresh_force(event.force) end)
script.on_event(defines.events.on_forces_merged, function(event) refresh_force(event.destination) end)
-- custom event of bobinserters (present only with that mod)
if defines.events.on_bobs_inserter_adjusted then
    script.on_event(defines.events.on_bobs_inserter_adjusted, on_entity_rotated)
end
script.on_event(defines.events.on_selected_entity_changed, on_entity_selected)
script.on_event(defines.events.on_player_display_scale_changed, on_scale_changed)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_setting_changed)
script.on_event(defines.events.on_gui_click, on_gui_clicked)
script.on_event('inserter-throughput-toggle', on_toggle)
script.on_init(init)
script.on_configuration_changed(init)
script.on_load(function()
    for index, data in pairs(storage.player_data or {}) do
        if data.text_object then viewers[index] = true end
    end
    script.on_nth_tick(60, next(viewers) and refresh_visible or nil)
    update_tick_handler()
end)
