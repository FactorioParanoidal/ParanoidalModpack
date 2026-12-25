-- Planner menu and cycling use the same catalog and selection policy. A hidden
-- menu is not required for cycling; the per-player table stores preferences only.
local events = require('utils/events')
local lib = require('utils/lib')
require('scripts/tape-measure')

local FLOW = 'picker_planner_flow'
local TYPES = {'blueprint', 'deconstruction-item', 'upgrade-item', 'blueprint-book', 'selection-tool'}
local function excluded(value)
    return value:find('^selection%-tool') or value:find('no-picker', 1, true)
end

local function available(player, name)
    if not (name and storage.planners[name] and prototypes.item[name]) then return false end
    if name == 'tree-killer' and script.active_mods['Shortcuts-ick'] then
        return player.is_shortcut_available(name)
    end
    local recipe = player.force.recipes[name]
    if not recipe or recipe.enabled then return true end
    if not (name:find('creative-mode', 1, true) and (player.admin or player.cheat_mode)) then return false end
    local api = remote.interfaces['creative-mode']
    return api and api.is_enabled and remote.call('creative-mode', 'is_enabled')
end

local function close(player)
    local flow = player.gui.center[FLOW]
    if not flow then return end
    flow.visible = false
    if player.opened == flow then player.opened = nil end
end

local function issue(player, pdata, name)
    if not player.cursor_stack then return false end
    if name == 'tree-killer' and script.active_mods['Shortcuts-ick'] then
        -- Only the owner knows which categories were requested. Never hand out
        -- an unfiltered demolition planner when the owner could not supply one.
        local api = remote.interfaces['Shortcuts-ick']
        if not api then return false end
        if api.give_environment_planner then
            if not remote.call('Shortcuts-ick', 'give_environment_planner', player.index) then return false end
        elseif api.on_lua_shortcut then
            remote.call('Shortcuts-ick', 'on_lua_shortcut', {player_index = player.index, prototype_name = name})
        else
            return false
        end
    else
        if not player.clear_cursor() then return false end
        local cursor = player.cursor_stack
        if not (cursor and cursor.set_stack(name)) then return false end
    end
    local cursor = player.cursor_stack
    if not (cursor and cursor.valid_for_read and cursor.name == name) then return false end
    player.cursor_stack_temporary = true
    pdata.last_planner = name
    close(player)
    return true
end

local function style(enabled)
    return enabled and 'picker_buttons_med' or 'picker_buttons_med_off'
end

local function preferences(pdata)
    pdata.planners = pdata.planners or {}
    return pdata.planners
end

local function build(player, pdata)
    local options = player.mod_settings
    local selected = preferences(pdata)
    local flow = player.gui.center.add{type = 'flow', name = FLOW, direction = 'vertical'}
    local frame = flow.add{type = 'frame', name = 'picker_planner_frame', direction = 'vertical', caption = {'planner-menu.header'}}
    local scroll = frame.add{type = 'scroll-pane', name = 'picker_planner_scroll'}
    local scale = player.display_scale
    scroll.style.maximal_height = math.min(options['picker-planner-height'].value,
        math.max(110, math.floor(player.display_resolution.height / scale) - 128))
    scroll.style.maximal_width = math.max(200, math.floor(player.display_resolution.width / scale) - 80)
    local grid = scroll.add{type = 'table', name = 'picker_planner_table', column_count = options['picker-planner-width'].value}
    for _, name in ipairs(storage.plan_order) do
        local item = prototypes.item[name]
        if item then
            grid.add{type = 'sprite-button', name = 'picker_planner_table_sprite_' .. name,
                sprite = 'item/' .. name, style = style(selected[name] ~= false),
                tooltip = {'planner-menu.button', item.localised_name, item.localised_description or ''}}
        end
    end
    return flow
end

local function refresh(player, pdata)
    local flow = player.gui.center[FLOW]
    if not flow then return end
    local open = flow.visible and player.opened == flow
    flow.destroy()
    if open then player.opened = build(player, pdata) end
end

events.on('picker-planner-menu', function(event)
    local player, pdata = lib.get_player(event.player_index)
    local flow = player.gui.center[FLOW]
    if flow and flow.visible then close(player); return end
    flow = flow or build(player, pdata)
    flow.visible = true
    player.opened = flow
end)

events.on(defines.events.on_gui_closed, function(event)
    local element = event.element
    if element and element.valid and element.name == FLOW and element.get_mod() == script.mod_name then
        element.visible = false
    end
end)

events.on_click('^picker_planner_table_sprite_(.+)$', function(event)
    local player, pdata = lib.get_player(event.player_index)
    local name = event.match
    if not storage.planners[name] then return end
    if event.button == defines.mouse_button_type.left then
        if available(player, name) then issue(player, pdata, name)
        else player.print({'planner-menu.not-enabled'}) end
    elseif event.button == defines.mouse_button_type.right then
        local selected = preferences(pdata)
        selected[name] = selected[name] == false
        event.element.style = style(selected[name])
    end
end)

local function resize(event)
    if not event.player_index then return end
    local player, pdata = lib.get_player(event.player_index)
    refresh(player, pdata)
end
events.on({defines.events.on_player_display_resolution_changed, defines.events.on_player_display_scale_changed}, resize)
events.on(defines.events.on_runtime_mod_setting_changed, function(event)
    if event.setting == 'picker-planner-height' or event.setting == 'picker-planner-width' then resize(event) end
end)

local function next_planner(player, pdata)
    local selected = preferences(pdata)
    local order, cursor = storage.plan_order, player.cursor_stack
    local held = cursor and cursor.valid_for_read and cursor.name
    local start = 0
    if held and storage.planners[held] then
        for i, name in ipairs(order) do if name == held then start = i; break end end
    elseif player.mod_settings['picker-remember-planner'].value then
        local last = pdata.last_planner
        if last and selected[last] ~= false and available(player, last) then return last end
    end
    for step = 1, #order do
        local name = order[(start + step - 1) % #order + 1]
        if selected[name] ~= false and available(player, name) then return name end
    end
end

events.on('picker-next-planner', function(event)
    local player, pdata = lib.get_player(event.player_index)
    local controller = player.controller_type
    if controller ~= defines.controllers.character and controller ~= defines.controllers.remote then return end
    local name = next_planner(player, pdata)
    if name and issue(player, pdata, name) then
        player.create_local_flying_text{text = prototypes.item[name].localised_name, create_at_cursor = true}
    end
end)

local function planners_changed()
    local names, enabled, order = {}, {}, {}
    for name, item in pairs(prototypes.get_item_filtered{{filter = 'type', type = TYPES}}) do
        local key = item.order or 'zzz'
        if not excluded(name) and not excluded(key) then
            enabled[name], order[name] = true, key
            names[#names + 1] = name
        end
    end
    table.sort(names, function(a, b)
        if order[a] == order[b] then return a < b end
        return order[a] < order[b]
    end)
    storage.planners, storage.plan_order, storage.nummber_of_planners = enabled, names, #names
    for _, player in pairs(game.players) do
        local _, pdata = lib.get_player(player.index)
        for name in pairs(pdata.planners or {}) do
            if not enabled[name] then pdata.planners[name] = nil end
        end
        if pdata.last_planner and not enabled[pdata.last_planner] then pdata.last_planner = nil end
        refresh(player, pdata)
    end
end
events.on({'on_init', 'on_configuration_changed'}, planners_changed)
