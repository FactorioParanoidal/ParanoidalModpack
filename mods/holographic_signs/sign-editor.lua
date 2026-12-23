local io = require('sign-settings')
local inputs = require('sign-inputs')
local display = require('sign-display')
local events = defines.events
local M = {}
local colors = {'r', 'g', 'b'}
local preview = {r={1,0.5,0.5}, g={0.5,1,0.5}, b={0.5,0.5,1}}

local function chooser(parent, draft)
    local name = draft.input
    if not name or inputs.children[name] then return end
    local kind = inputs.selector[name]
    if kind then
        local params = {name='hs_choice', type='choose-elem-button', elem_type=kind}
        if kind == 'entity' then params.elem_filters = {{filter='entity-with-health'}} end
        if name == 'hs_signal' then params.tooltip = {'hs_auto_signal'} end
        local choice = parent.add(params)
        local value = inputs.copy(draft)[inputs.field[kind]]
        choice.elem_value = value
        draft[inputs.field[kind]] = value
    end
    if inputs.is_ratio(name) then
        parent.add{type='drop-down', name='hs_period', items=inputs.options, selected_index=draft.sub_option or 2}
    end
end

local function select_input(frame, draft)
    local panel = frame.hs_body.hs_inputs
    panel.clear()
    panel.visible = true
    local name = draft.input
    if name then
        local row = panel.add{type='flow', direction='horizontal'}
        row.add{type='sprite-button', name='hs_remove_input', sprite='utility/close', style='tool_button', tooltip={'hs_remove_input'}}
        local label = row.add{type='label', caption={name}}
        label.style.single_line = false
        label.style.maximal_width = 332
    end
    local group = name and inputs.children[name] or (not name and inputs.groups)
    if group then
        for _, child in ipairs(group) do
            if inputs.children[child] or inputs.valid(child) then
                local option = panel.add{type='radiobutton', name=child, state=false, caption={child}, tooltip={child}}
                option.style.maximal_width = 370
            end
        end
    else chooser(panel, draft) end
end

local function color_of(panel)
    local color = {}
    for _, channel in ipairs(colors) do color[channel] = panel.hs_channels[channel].slider_value end
    return color
end

local function color_panel(frame, draft)
    local body = frame.hs_body
    if body.hs_color_frame then body.hs_color_frame.destroy(); return end
    local panel = body.add{type='frame', name='hs_color_frame', direction='vertical', caption={'hs_color'}}
    local rows = panel.add{type='table', name='hs_channels', column_count=2}
    local color = draft.text_color or {r=1, g=1, b=1}
    for _, channel in ipairs(colors) do
        rows.add{type='label', caption=channel:upper()}.style.font_color = preview[channel]
        rows.add{type='slider', name=channel, value=color[channel], minimum_value=0, maximum_value=1}
    end
    local actions = panel.add{type='flow', name='hs_colors', direction='horizontal'}
    actions.add{type='sprite-button', name='hs_cancel_color', sprite='utility/close', style='tool_button', tooltip={'gui.cancel'}}
    actions.add{type='sprite-button', name='hs_apply_color', sprite='utility/check_mark_green', style='tool_button', tooltip={'gui.confirm'}}
    actions.add{type='label', name='hs_preview', caption={'hs_color'}}.style.font_color = color
end

local function resize(player, frame)
    local resolution, scale = player.display_resolution, player.display_scale
    frame.hs_body.style.maximal_height = math.max(100, math.min(540, math.floor(resolution.height / scale)-280))
end

local function open(player, entity)
    if not (entity.unit_number and entity.force == player.force) then return end
    local screen = player.gui.screen
    if screen.frame_holo_sign and not io.frame(player) then return end
    io.close(player)
    local draft = io.begin(player, entity, inputs.copy(storage.signs[entity.unit_number]))
    local frame = screen.add{type='frame', name='frame_holo_sign', direction='vertical'}
    add_gui_frame_title_and_close_bt(frame, {'', '[img=item/hs_holo_sign] ', {'holographic_sign'}})
    local row = frame.add{type='table', name='tab1', column_count=3}
    row.add{type='label', caption={'hs_icon'}}.style.font = 'default-bold'
    row.add{type='label', caption={'hs_text'}}.style.font = 'default-bold'
    row.add{type='switch', name='hs_sw_onoff', tooltip={'hs_on_off'}, allow_none_state=false, switch_state=draft.state or 'right'}
    row.add{type='choose-elem-button', name='hs_icon_bt', elem_type='signal'}.elem_value = draft.icon
    row.add{type='textfield', name='hs_text_field', text=draft.text or '', icon_selector=true, tooltip={'hs_text_hint'}}.style.width = 288
    row.add{type='sprite-button', name='bt_hs_text_color', style='tool_button', sprite='utility/brush_icon', tooltip={'hs_color'}}
    frame.add{type='checkbox', name='hs_cb_add_map', caption={'hs_add_tag'}, state=draft.add_tag or false}
    frame.add{type='checkbox', name='hs_cb_plain_text', caption={'hs_plain_text'}, state=draft.plain_text or false}
    local body = frame.add{type='scroll-pane', name='hs_body', direction='vertical', horizontal_scroll_policy='never'}
    body.style.horizontally_stretchable = true
    local notes = body.add{type='text-box', name='hs_textbox', text=draft.textbox or '', icon_selector=true, visible=draft.show_textbox or false}
    notes.style.width, notes.style.height, notes.word_wrap = 375, 100, true
    body.add{type='flow', name='hs_inputs', direction='vertical', visible=false}
    if draft.input then select_input(frame, draft) end
    local buttons = frame.add{type='flow', name='tab3', direction='horizontal'}
    buttons.style.horizontally_stretchable = true
    buttons.add{type='sprite-button', sprite='utility/close', name='bt_destroy_my_2parent', style='back_button', tooltip={'gui.cancel'}}
    buttons.add{type='sprite-button', name='bt_holo_sign_textbox', tooltip={'bt_holo_sign_textbox'}, style='tool_button', sprite='utility/custom_tag_icon'}
    buttons.add{type='sprite-button', name='bt_holo_sign_inputs', tooltip={'bt_holo_sign_inputs'}, style='tool_button', sprite='utility/logistic_network_panel_black'}
    buttons.add{type='empty-widget'}.style.horizontally_stretchable = true
    buttons.add{type='button', caption={'gui.confirm'}, name='bt_holo_sign_ok', tooltip={'bt_holo_sign_confirm'}, style='confirm_button'}
    resize(player, frame)
    frame.auto_center = true
    player.opened = frame
end

local function save(player, draft, frame)
    if not inputs.complete(draft) then
        frame.hs_body.hs_inputs.visible = true
        player.print({'hs_incomplete_input'})
        return
    end
    draft.text, draft.icon = frame.tab1.hs_text_field.text, frame.tab1.hs_icon_bt.elem_value
    draft.add_tag, draft.plain_text = frame.hs_cb_add_map.state, frame.hs_cb_plain_text.state
    draft.textbox, draft.show_textbox = frame.hs_body.hs_textbox.text, frame.hs_body.hs_textbox.visible
    local live = io.commit(player, draft, inputs.copy(draft))
    if not live then return end
    storage.signs[live.entity.unit_number] = live
    display.apply(live)
    io.close(player, frame)
end

script.on_event(events.on_gui_click, function(event)
    local player, draft, frame = io.event(event)
    if not player then return end
    local name, body = event.element.name, frame.hs_body
    if name == 'bt_destroy_my_2parent' then io.close(player, frame)
    elseif name == 'bt_holo_sign_ok' then save(player, draft, frame)
    elseif name == 'bt_holo_sign_textbox' then body.hs_textbox.visible = not body.hs_textbox.visible
    elseif name == 'bt_holo_sign_inputs' then
        if #body.hs_inputs.children == 0 then select_input(frame, draft)
        else body.hs_inputs.visible = not body.hs_inputs.visible end
    elseif name == 'hs_remove_input' then
        draft.input, draft.sub_option = nil, nil
        select_input(frame, draft)
    elseif name == 'bt_hs_text_color' then color_panel(frame, draft)
    elseif name == 'hs_apply_color' or name == 'hs_cancel_color' then
        if name == 'hs_apply_color' then draft.text_color = color_of(body.hs_color_frame) end
        body.hs_color_frame.destroy()
    end
end)

script.on_event(events.on_gui_checked_state_changed, function(event)
    local player, draft, frame = io.event(event)
    local option = event.element
    if player and option.type == 'radiobutton' and option.parent == frame.hs_body.hs_inputs then
        draft.input = option.name
        select_input(frame, draft)
    end
end)

script.on_event(events.on_gui_elem_changed, function(event)
    local player, draft, frame = io.event(event)
    local choice = event.element
    if not player or choice.name ~= 'hs_choice' then return end
    local kind, value = choice.elem_type, choice.elem_value
    draft[inputs.field[kind]] = value
    local button = frame.tab1.hs_icon_bt
    if not value or button.elem_value or draft.input == 'hs_hologram_image' then return end
    if kind == 'signal' then button.elem_value = value
    elseif kind == 'item-with-quality' then button.elem_value = {type='item', name=value.name, quality=value.quality}
    else button.elem_value = {type=kind, name=value} end
end)

script.on_event(events.on_gui_selection_state_changed, function(event)
    local player, draft = io.event(event)
    if player and event.element.name == 'hs_period' then draft.sub_option = event.element.selected_index end
end)

script.on_event(events.on_gui_value_changed, function(event)
    local player, _, frame = io.event(event)
    if player and event.element.type == 'slider' then
        local panel = frame.hs_body.hs_color_frame
        panel.hs_colors.hs_preview.style.font_color = color_of(panel)
    end
end)

script.on_event(events.on_gui_switch_state_changed, function(event)
    local player, draft = io.event(event)
    if not player or event.element.name ~= 'hs_sw_onoff' then return end
    local previous = draft.state
    draft.state = event.element.switch_state
    local live = io.commit(player, draft)
    if live then
        storage.signs[live.entity.unit_number] = live
        display.apply(live)
    else
        draft.state = previous
        event.element.switch_state = previous or 'right'
    end
end)

script.on_event(events.on_gui_opened, function(event)
    local player, entity = game.get_player(event.player_index), event.entity
    if not player then return end
    if entity and entity.valid and entity.name == 'hs_holo_sign' then open(player, entity)
    else
        local frame = io.frame(player)
        if frame and player.opened ~= frame then io.close(player, frame) end
    end
end)

script.on_event(events.on_gui_closed, function(event)
    if not (event.element and event.element.valid and event.element.name == 'frame_holo_sign') then return end
    local player = game.get_player(event.player_index)
    if player then io.close(player, event.element) end
end)

script.on_event({events.on_pre_player_removed, events.on_player_changed_force}, function(event)
    local player = game.get_player(event.player_index)
    if player and storage.players then io.close(player) end
end)

script.on_event({events.on_player_display_resolution_changed, events.on_player_display_scale_changed}, function(event)
    local player = game.get_player(event.player_index)
    local frame = io.frame(player)
    if frame and frame.hs_body then resize(player, frame) end
end)

function M.reconcile()
    local drafts = {}
    for _, player in pairs(game.players) do
        local draft = storage.players[player.index]
        local frame = io.frame(player)
        if frame and frame.hs_body and draft and draft.base_revision and draft.entity and draft.entity.valid
            and draft.entity.force == player.force and draft.force_index == player.force_index then
            -- Keep text in its widgets, but rebuild prototype selectors after a mod change.
            local visible = frame.hs_body.hs_inputs.visible
            io.assign(draft, inputs.copy(draft))
            select_input(frame, draft)
            frame.hs_body.hs_inputs.visible = visible
            drafts[player.index] = draft
        elseif frame then io.close(player, frame) end
    end
    storage.players = drafts
end
return M
