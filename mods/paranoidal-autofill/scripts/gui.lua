-- Toolbar button and player-owned autofill rules. GUI Unifier depends on
-- these exact element names and on the frame living under gui.screen.
local mod_gui = require('mod-gui')
local compat = require('__paranoidal-autofill__/scripts/compat')
local state = require('__paranoidal-autofill__/scripts/state')
local choices = require('__paranoidal-autofill__/scripts/choices')
local M = {BUTTON = 'paranoidal_autofill_button', FRAME = 'paranoidal_autofill_frame'}
local L = 'paranoidal-autofill.'

function M.ensure_button(player)
    if not (player and player.valid) then return end
    local flow = mod_gui.get_button_flow(player)
    if flow[M.BUTTON] then return end
    local preferences = settings.get_player_settings(player)
    local option = preferences['gu_button_style_setting']
    local shown = preferences['gu_button_' .. M.BUTTON]
    local button = {type = 'sprite-button', name = M.BUTTON, sprite = 'paranoidal-autofill-button',
        visible = not shown or shown.value, style = option and option.value or mod_gui.button_style,
        tooltip = {L .. 'button-tooltip'}}
    if not pcall(flow.add, button) then
        button.style = mod_gui.button_style
        flow.add(button)
    end
end

function M.recreate_button(player)
    local old = mod_gui.get_button_flow(player)[M.BUTTON]
    if old and old.get_mod() == script.mod_name then old.destroy() end
    M.ensure_button(player)
end

local function frame_of(player)
    return player.gui.screen[M.FRAME]
end

function M.close(player)
    local frame = frame_of(player)
    if frame then frame.destroy() end
end

local function list_of(player)
    local frame = frame_of(player)
    return frame and frame.content and frame.content.scroll and frame.content.scroll.list
end

function M.resize(player)
    local frame = frame_of(player)
    if not frame then return end
    local screen, scale = player.display_resolution, player.display_scale
    local scroll = frame.content.scroll
    scroll.horizontal_scroll_policy = 'auto'
    scroll.style.maximal_width = math.max(320, math.floor(screen.width / scale) - 80)
    scroll.style.maximal_height = math.max(96, math.min(520, math.floor(screen.height / scale) - 230))
end

local function add_slot(row, ri, si, item, filter)
    local col = row.add {type = 'flow', name = 'slot_' .. si, direction = 'vertical'}
    col.style.vertical_spacing, col.style.horizontal_align = 2, 'center'
    col.add {
        type = 'choose-elem-button', name = 'choice', elem_type = 'item-with-quality',
        ['item-with-quality'] = item and {name = item.name, quality = item.quality} or nil,
        elem_filters = filter, style = 'slot_button',
        tooltip = {L .. (item and 'item-tooltip' or 'add-item-tooltip')},
        tags = {paf = 'item', ri = ri, si = si},
    }
    if not item then return end
    local field = col.add {
        type = 'textfield', text = tostring(item.count), numeric = true, allow_decimal = false,
        allow_negative = false, lose_focus_on_confirm = true, tooltip = {L .. 'count-tooltip'},
        style = 'short_number_textfield', tags = {paf = 'count', ri = ri, si = si},
    }
    field.style.width, field.style.horizontal_align = 52, 'center'
end

local function update_items(row, rule, index, available, rebuild)
    local chosen, fresh = available.items(rule)
    local items = row.slots
    if rebuild then items.clear() end
    for si, item in ipairs(rule.items) do
        local slot = items['slot_' .. si]
        if slot then slot.choice.elem_filters = chosen else add_slot(items, index, si, item, chosen) end
    end
    local next_slot = #rule.items + 1
    local extra = items['slot_' .. next_slot]
    if fresh and next_slot <= state.MAX_ITEMS then
        if items.empty_hint then items.empty_hint.destroy() end
        if extra then extra.choice.elem_filters = fresh else add_slot(items, index, next_slot, nil, fresh) end
    else
        if extra then extra.destroy() end
        if next_slot == 1 and not items.empty_hint then
            local hint = items.add {type = 'label', name = 'empty_hint', caption = {L .. 'no-items'}}
            hint.style.top_margin, hint.style.font_color = 8, {0.75, 0.75, 0.75}
        end
    end
end

local function add_row(list, rule, index, available)
    local row = list.add {type = 'flow', name = 'rule_' .. index, direction = 'horizontal'}
    row.style.vertical_align, row.style.horizontal_spacing = 'top', 8
    local check = row.add {type = 'checkbox', state = rule.enabled, tooltip = {L .. 'rule-tooltip'},
        tags = {paf = 'toggle', ri = index}}
    check.style.top_margin = 10
    row.add {type = 'choose-elem-button', name = 'building', elem_type = 'entity', entity = rule.entity,
        elem_filters = available.entities(rule.entity), style = 'slot_button', tooltip = {L .. 'building-tooltip'},
        tags = {paf = 'entity', ri = index}}
    local arrow = row.add {type = 'label', caption = '→'}
    arrow.style.font, arrow.style.top_margin = 'default-large-bold', 8
    local items = row.add {type = 'flow', name = 'slots', direction = 'horizontal'}
    items.style.horizontal_spacing = 4
    update_items(row, rule, index, available, true)
    row.add {type = 'empty-widget'}.style.horizontally_stretchable = true
    local del = row.add {type = 'sprite-button', sprite = 'utility/trash', style = 'tool_button_red',
        tooltip = {L .. 'delete'}, tags = {paf = 'delete', ri = index}}
    del.style.top_margin = 6
    list.add {type = 'line'}
end

local function update_add(list, available)
    local row = list.add_rule or list.add {type = 'flow', name = 'add_rule', direction = 'horizontal'}
    row.style.vertical_align, row.style.horizontal_spacing = 'center', 8
    local filter = available.entities()
    if filter and row.building then row.building.elem_filters = filter; return end
    row.clear()
    if filter then
        row.add {type = 'choose-elem-button', name = 'building', elem_type = 'entity', elem_filters = filter,
            style = 'slot_button', tooltip = {L .. 'new-building-tooltip'}, tags = {paf = 'new-entity'}}
        row.add {type = 'label', caption = {L .. 'new-building'}}
    else
        local none = row.add {type = 'label', caption = {L .. 'no-buildings'}}
        none.style.font_color = {0.75, 0.75, 0.75}
    end
end

function M.refresh(player)
    local list = list_of(player)
    if not list then return end
    local data = state.player(player.index)
    local available = choices.new(player.force, data.show ~= 'all')
    list.clear()
    for i, rule in ipairs(data.rules) do add_row(list, rule, i, available) end
    update_add(list, available)
end

-- Research changes and mode switches need new filters, not new textfields.
-- An old save can still contain the original unnamed rows: upgrade those once.
function M.refresh_filters(player, force_change)
    local list = list_of(player)
    if not list then return end
    local data = state.player(player.index)
    if force_change and data.show == 'all' then return end
    if not list.add_rule then return M.refresh(player) end
    local available = choices.new(player.force, data.show ~= 'all')
    for i, rule in ipairs(data.rules) do
        local row = list['rule_' .. i]
        if not row then return M.refresh(player) end
        row.building.elem_filters = available.entities(rule.entity)
        update_items(row, rule, i, available, false)
    end
    update_add(list, available)
end

local function refresh_row(player, data, index, building_changed)
    local list = list_of(player)
    local row = list and list['rule_' .. index]
    if not row then return M.refresh(player) end
    local rule = data.rules[index]
    local available = choices.new(player.force, data.show ~= 'all')
    if building_changed then
        row.building.elem_filters = available.entities(rule.entity)
        row.building.elem_value = rule.entity
    end
    update_items(row, rule, index, available, true)
end

local function add_switch(content, caption, settings)
    local row = content.add {type = 'flow', direction = 'horizontal'}
    row.style.vertical_align, row.style.horizontal_spacing = 'center', 12
    row.add {type = 'label', caption = {L .. caption}, tooltip = settings.tooltip, style = 'caption_label'}
    row.add(settings)
end

function M.open(player)
    M.close(player)
    local data = state.player(player.index)
    local frame = player.gui.screen.add {type = 'frame', name = M.FRAME, direction = 'vertical'}
    frame.style.minimal_width = 420
    local bar = frame.add {type = 'flow', direction = 'horizontal'}
    bar.drag_target, bar.style.horizontal_spacing = frame, 8
    bar.add {type = 'label', caption = {L .. 'title'}, style = 'frame_title', ignored_by_interaction = true}
    local drag = bar.add {type = 'empty-widget', style = 'draggable_space_header', ignored_by_interaction = true}
    drag.style.height, drag.style.horizontally_stretchable, drag.style.right_margin = 24, true, 4
    bar.add {type = 'sprite-button', sprite = 'utility/close', style = 'frame_action_button',
        tooltip = {'gui.close-instruction'}, tags = {paf = 'close'}}
    local content = frame.add {type = 'frame', name = 'content', direction = 'vertical', style = 'inside_shallow_frame_with_padding'}
    add_switch(content, 'on-build', {type = 'switch', switch_state = data.on_build and 'right' or 'left',
        left_label_caption = {L .. 'off'}, right_label_caption = {L .. 'on'},
        tooltip = {L .. 'on-build-tooltip'}, tags = {paf = 'on-build'}})
    add_switch(content, 'show', {type = 'switch', switch_state = data.show == 'all' and 'right' or 'left',
        left_label_caption = {L .. 'show-learned'}, left_label_tooltip = {L .. 'show-learned-tooltip'},
        right_label_caption = {L .. 'show-all'}, right_label_tooltip = {L .. 'show-all-tooltip'}, tags = {paf = 'show'}})
    content.add {type = 'line'}
    local scroll = content.add {type = 'scroll-pane', name = 'scroll', direction = 'vertical'}
    local list = scroll.add {type = 'flow', name = 'list', direction = 'vertical'}
    list.style.vertical_spacing = 6
    M.resize(player)
    M.refresh(player)
    content.add {type = 'line'}
    local hint = content.add {type = 'label', caption = {L .. 'hint'}}
    hint.style.font_color = {0.75, 0.75, 0.75}
    frame.force_auto_center()
    player.opened = frame
end

function M.toggle(player)
    if frame_of(player) then M.close(player) else M.open(player) end
end

local function own(element)
    if not (element and element.valid) then return end
    local tags = element.tags
    if tags and tags.paf and element.get_mod() == script.mod_name then return tags end
end

local function remove_rule(player, data, index)
    if data.rules[index] then table.remove(data.rules, index); state.invalidate(data) end
    M.refresh(player)
end

function M.on_click(event)
    local element = event.element
    if not (element and element.valid) then return end
    if element.name == M.BUTTON and element.get_mod() == script.mod_name then
        return M.toggle(game.get_player(event.player_index))
    end
    local tags = own(element)
    if not tags then return end
    local player = game.get_player(event.player_index)
    if tags.paf == 'close' then M.close(player)
    elseif tags.paf == 'delete' then remove_rule(player, state.player(player.index), tags.ri) end
end

local function change_building(player, data, index, value)
    local rule = index and data.rules[index]
    if index and not rule then return M.refresh(player) end
    if not value then
        if rule then remove_rule(player, data, index) end
        return
    end
    if rule and rule.entity == value then return end
    if state.find_rule(data, value) then
        player.create_local_flying_text {text = {L .. 'already-added'}, create_at_cursor = true}
        player.play_sound {path = 'utility/cannot_build'}
    elseif compat.canonical(value) == value then
        state.invalidate(data)
        if not rule then
            data.rules[#data.rules + 1] = {entity = value, enabled = true, items = {}}
            return M.refresh(player)
        end
        local kept = {}
        for _, item in ipairs(rule.items) do
            if state.item_allowed(value, item.name, item.quality) then kept[#kept + 1] = item end
        end
        rule.entity, rule.items = value, kept
    end
    if rule then refresh_row(player, data, index, true) else M.refresh(player) end
end

function M.on_elem_changed(event)
    local tags = own(event.element)
    if not tags then return end
    local player = game.get_player(event.player_index)
    local data, value = state.player(event.player_index), event.element.elem_value
    if tags.paf == 'new-entity' or tags.paf == 'entity' then
        return change_building(player, data, tags.ri, value)
    end
    if tags.paf ~= 'item' then return end
    local rule, si = data.rules[tags.ri], tags.si
    if not rule or si > #rule.items + 1 then return M.refresh(player) end
    local old = rule.items[si]
    if not value then
        if old then table.remove(rule.items, si) end
    elseif state.item_allowed(rule.entity, value.name, value.quality) then
        if old then
            old.name, old.quality = value.name, value.quality
        elseif si <= state.MAX_ITEMS then
            rule.items[si] = {name = value.name, quality = value.quality, count = state.default_count(value.name)}
        end
    end
    refresh_row(player, data, tags.ri, false)
end

local function edit_count(event, commit)
    local field = event.element
    local tags = own(field)
    if not tags or tags.paf ~= 'count' then return end
    local rule = state.player(event.player_index).rules[tags.ri]
    local item = rule and rule.items[tags.si]
    if not item then return end
    local n = tonumber(field.text)
    if n and n >= 1 then item.count = state.clamp_count(n) end
    if commit or (n and n > state.MAX_COUNT) then field.text = tostring(item.count) end
end
function M.on_text_changed(event) edit_count(event, false) end
function M.on_confirmed(event) edit_count(event, true) end

function M.on_checked(event)
    local tags = own(event.element)
    if not tags or tags.paf ~= 'toggle' then return end
    local rule = state.player(event.player_index).rules[tags.ri]
    if rule then rule.enabled = event.element.state end
end

function M.on_switch(event)
    local tags = own(event.element)
    if not tags then return end
    local data = state.player(event.player_index)
    local right = event.element.switch_state == 'right'
    if tags.paf == 'on-build' then data.on_build = right
    elseif tags.paf == 'show' then
        data.show = right and 'all' or 'learned'
        M.refresh_filters(game.get_player(event.player_index), false)
    end
end

function M.on_closed(event)
    local element = event.element
    if element and element.valid and element.name == M.FRAME and element.get_mod() == script.mod_name then element.destroy() end
end

return M
