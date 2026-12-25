--[[ Copyright (c) 2019 - 2026 Picklock
 * Part of Picklocks Inserter. GPL-3.0-or-later; see License.md.
 * Paranoidal: independent selection and train triggers share the hand-return path.
--]]
local selection = require('scripts.selection')
local train_left = require('scripts.trains')
local events = defines.events
local selector, shortcut = 'PI_inserter_selector', 'PI_inserter_selector_ui_sc'
local options = {}
for _, name in ipairs({
    'PI_temp_unlock', 'PI_clear_inserter', 'PI_target_selection', 'PI_keep_selected',
    'PI_set_mark', 'PI_clear_max', 'PI_target_train_stop', 'PI_lines_to_check', 'PI_extend_length',
}) do
    options[name] = settings.global[name].value
end

local function shortcut_for(player)
    player.set_shortcut_available(shortcut, options.PI_target_selection)
end

local function shortcuts()
    for _, player in pairs(game.players) do shortcut_for(player) end
end

local function may_select(player)
    if not (player and player.valid and options.PI_target_selection) then return false end
    local group = player.permission_group
    return not group or group.allows_action(defines.input_action.select_area)
end

local function equip(event)
    local player = game.get_player(event.player_index)
    if not may_select(player) or not player.cursor_stack then return end
    if player.clear_cursor() then
        local stack = player.cursor_stack
        if stack and not stack.valid_for_read then stack.set_stack{name = selector, count = 1} end
    end
end

local ticking, on_tick = false, nil
local function sync_tick()
    local db = storage.PI_db_inserters
    local active = not not (options.PI_target_selection and db and db[1])
    if active == ticking then return end
    script.on_event(events.on_tick, active and on_tick or nil)
    ticking = active
end

on_tick = function(event)
    selection.tick(event.tick, options)
    sync_tick()
end

local function train_state(event)
    train_left(event, options)
end

local function sync_train()
    script.on_event(events.on_train_changed_state, options.PI_target_train_stop and train_state or nil)
end

local function selected(event)
    if event.item ~= selector then return end
    local player = game.get_player(event.player_index)
    if not may_select(player) then return end
    selection.select(event.entities, player.force, options, event.name == events.on_player_alt_selected_area)
    sync_tick()
end

local function destroyed(event)
    if event.type ~= defines.target_type.entity or not event.useful_id then return end
    local index = storage.PI_db_set
    if index and not index[event.useful_id] then return end
    if not (storage.PI_db_inserters and storage.PI_db_inserters[1]) then return end
    selection.destroyed(event.useful_id, options)
    sync_tick()
end

local function moved(event)
    local arm = event.moved_entity or event.entity
    local unit = event.start_unit_number or (arm and arm.valid and arm.unit_number)
    if not unit then return end
    local index = storage.PI_db_set
    if index and not index[unit] then return end
    if not (storage.PI_db_inserters and storage.PI_db_inserters[1]) then return end
    selection.moved(unit, arm, options)
    sync_tick()
end

local function register()
    sync_tick()
    sync_train()
    local api = remote.interfaces.PickerDollies
    if api and api.dolly_moved_entity_id then
        script.on_event(remote.call('PickerDollies', 'dolly_moved_entity_id'), moved)
    end
end

local function configure()
    for name in pairs(options) do options[name] = settings.global[name].value end
    selection.rebuild(options)
    shortcuts()
    register()
end

script.on_init(configure)
script.on_configuration_changed(configure)
script.on_load(register)
script.on_event(events.on_runtime_mod_setting_changed, function(event)
    local name = event.setting
    if options[name] == nil then return end
    options[name] = settings.global[name].value
    if name == 'PI_target_selection' then
        shortcuts()
        selection.refresh_marks(options)
        sync_tick()
    elseif name == 'PI_set_mark' then
        selection.refresh_marks(options)
    elseif name == 'PI_target_train_stop' then
        sync_train()
    end
end)
script.on_event({events.on_player_created, events.on_player_joined_game}, function(event)
    local player = game.get_player(event.player_index)
    if player then shortcut_for(player) end
end)
script.on_event(events.on_forces_merged, function()
    selection.rebuild(options)
    sync_tick()
end)
script.on_event({events.on_player_selected_area, events.on_player_alt_selected_area}, selected)
script.on_event('PI_inserter_selector_ui', equip)
script.on_event(events.on_lua_shortcut, function(event)
    if event.prototype_name == shortcut then equip(event) end
end)
script.on_event('pi-orphan-mark-del-key', function(event)
    local player = game.get_player(event.player_index)
    if player then selection.remove_orphans(player, options) end
end)
script.on_event(events.on_object_destroyed, destroyed)
script.on_event(events.script_raised_teleported, moved, {{filter = 'type', type = 'inserter'}})
script.on_event({events.on_player_rotated_entity, events.on_player_flipped_entity}, moved)
