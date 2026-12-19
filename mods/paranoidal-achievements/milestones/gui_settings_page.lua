local preset_loader = require("milestones.presets_loader")
local events = require("scripts.events")
local flib_table = require("__flib__.table")
local rows = require("milestones.editor_rows")
require("milestones.milestones_util")

-- Absolute row numbers in the draft; separators exist only in the current page's GUI.
local PAGE = 80
local function page_of(index) return math.floor((index - 1) / PAGE) + 1 end
local function page_count(draft) return math.max(1, math.ceil(#draft.rows / PAGE)) end
local function offset(draft) return (draft.page - 1) * PAGE end
local function row_index(draft, flow) return offset(draft) + (flow.get_index_in_parent() + 1) / 2 end
local function child_index(draft, index) return (index - offset(draft)) * 2 - 1 end

local function outer(state) return state.settings_flow.parent.parent end
local function dropdown(state) return outer(state).milestones_preset_flow.milestones_preset_dropdown end

local function capture(state)
    local draft = state.settings_draft
    local children = state.settings_flow.children
    if not draft then
        -- Unpaged editors saved before this version used child indices for their selection.
        local menu = dropdown(state)
        local preset = menu.tags.imported and "Imported" or menu.selected_index > 0 and menu.get_item(menu.selected_index)
        draft = {rows={}, page=1, selected={}, preset=preset or storage.current_preset_name,
            original=state.editing_original_rows, revision=state.settings_revision or 0, legacy=true}
        local old = state.settings_selection_indexes or {}
        for i = 1, #children, 2 do
            if old[i] then draft.selected[(i + 1) / 2] = true end
        end
        state.settings_draft = draft
    end
    local first = offset(draft)
    for i = 1, #children, 2 do
        local index = first + (i + 1) / 2
        draft.rows[index] = rows.capture(children[i], draft.rows[index])
    end
    return draft
end

function get_resulting_milestones_array(player_index, origins)
    local draft = capture(storage.players[player_index])
    local result = {}
    for _, row in ipairs(draft.rows) do
        -- An intentionally cleared picker is an omitted row. Keep empty group names for
        -- the validator and keep unavailable targets that the editor never changed.
        if row.name ~= nil then
            result[#result + 1] = row
            if origins and row.source_index then origins[#result] = row.source_index end
        end
    end
    return result
end

local function update_buttons(state)
    local draft = state.settings_draft
    local selected = next(draft.selected) ~= nil
    local panel = outer(state)
    for _, button in ipairs(panel.milestones_button_flow.children) do
        button.enabled = selected or #draft.rows == 0
    end
    panel.milestones_delete_settings_button.enabled = selected
end

local function navigation(panel)
    local bar = panel.milestones_editor_pages
    if bar then return bar end
    bar = panel.add{type="flow", name="milestones_editor_pages", direction="horizontal", index=2, style="milestones_horizontal_flow_center"}
    bar.add{type="button", name="previous", caption="<", tooltip={"milestones.previous_page"}, tags={action="milestones_editor_page", direction=-1}}
    bar.add{type="label", name="page_label"}
    bar.add{type="button", name="following", caption=">", tooltip={"milestones.next_page"}, tags={action="milestones_editor_page", direction=1}}
    return bar
end

local function render(state, target)
    local draft, list = state.settings_draft, state.settings_flow
    draft.legacy = nil
    local pages = page_count(draft)
    draft.page = math.max(1, math.min(target and page_of(target) or draft.page, pages))
    local first = offset(draft) + 1
    local bar = navigation(outer(state))
    bar.visible = pages > 1
    bar.previous.enabled = draft.page > 1
    bar.following.enabled = draft.page < pages
    bar.page_label.caption = {"milestones.page", draft.page, pages}
    list.clear()
    local focus
    for index = first, math.min(first + PAGE - 1, #draft.rows) do
        if index ~= first then list.add{type="line"} end
        local flow = rows.add(list, draft.rows[index], index, #draft.rows, draft.selected[index])
        if index == target then focus = flow end
    end
    update_buttons(state)
    if focus then list.parent.scroll_to_element(focus) else list.parent.scroll_to_top() end
    return focus
end

local function select_preset(state, preset, modified)
    local menu = dropdown(state)
    local index = table_get_index(storage.valid_preset_names, preset)
    local imported = preset == "Imported"
    menu.selected_index = index or 0
    menu.tags = {action="milestones_change_preset", imported=imported}
    if imported then menu.caption = {"milestones.settings_imported"}
    elseif not index then menu.caption = {"milestones.settings_unavailable_preset", preset or ""}
    elseif modified then menu.caption = {"", preset, " ", {"milestones.settings_preset_modified"}}
    else menu.caption = preset end
end

local function start_draft(state, source, preset, original)
    local list = original and flib_table.deep_copy(source) or source
    if original then
        for i, row in ipairs(list) do
            if row.type ~= "alias" and row.type ~= "group" then row.source_index = i end
        end
    end
    local previous = state.settings_draft
    state.settings_draft = {rows=list, page=1, selected={}, preset=preset, original=original,
        revision=previous and previous.revision or state.settings_revision or storage.milestones_revision or 0}
    local modified = false
    if original and presets[preset] then
        local current = validate_milestones(source)
        local defaults = validate_milestones(preset_loader.defaults(preset))
        modified = not current or not defaults or not flib_table.deep_compare(current, defaults)
    end
    select_preset(state, preset, modified)
    render(state)
end

function release_milestones_editor(state)
    state.settings_draft, state.settings_flow, state.settings_revision = nil, nil, nil
    state.settings_selection_indexes, state.editing_original_rows = nil, nil
end

function resize_milestones_editor(player)
    local state = storage.players[player.index]
    local list = state and state.settings_flow
    if not (list and list.valid) then return end
    local width = math.floor(player.display_resolution.width / player.display_scale)
    local height = math.floor(player.display_resolution.height / player.display_scale)
    local side = state.outer_frame.milestones_settings_import_export
    local reserved = 80
    if side.visible then
        local scroll = side.milestones_settings_import_export_inside.milestones_import_export_scroll
        if scroll then
            local box = scroll.milestones_settings_import_export_textbox
            local side_width = math.max(180, math.min(600, math.floor(width * 0.35)))
            box.style.width = side_width
            scroll.style.maximal_height = math.max(120, height - 220)
            reserved = reserved + side_width + 48
        end
    end
    list.parent.style.maximal_height = math.max(120, height - 272)
    list.parent.style.maximal_width = math.max(200, width - reserved)
end

function build_settings_page(player)
    local state = storage.players[player.index]
    release_milestones_editor(state)
    local main = get_main_frame(player.index)
    main.milestones_titlebar.milestones_main_label.caption = {"milestones.settings_title"}
    main.milestones_titlebar.milestones_settings_button.visible = false
    main.milestones_titlebar.milestones_close_button.visible = false
    main.milestones_dialog_buttons.visible = true
    local panel = get_inner_frame(player.index).add{type="flow", name="milestones_settings_outer_flow", direction="vertical", style="milestones_settings_outer_flow"}
    local presets_bar = panel.add{type="flow", name="milestones_preset_flow", direction="horizontal", style="milestones_horizontal_flow_center"}
    presets_bar.add{type="label", caption={"milestones.settings_preset"}, style="caption_label"}
    presets_bar.add{type="drop-down", name="milestones_preset_dropdown", items=storage.valid_preset_names}
    presets_bar.add{type="button", caption={"milestones.settings_reset_preset"}, tooltip={"milestones.settings_reset_preset_tooltip"},
        style="milestones_stretchable_button", tags={action="milestones_reset_preset"}}
    for _, kind in ipairs({"import", "export"}) do
        presets_bar.add{type="sprite-button", name="milestones_" .. kind .. "_button", tooltip={"milestones.settings_" .. kind},
            sprite="utility/" .. kind .. "_slot", style="tool_button", tags={action="milestones_open_" .. kind}}
    end
    navigation(panel)
    local scroll = panel.add{type="scroll-pane", name="milestones_settings_scroll", style="milestones_settings_scroll"}
    state.settings_flow = scroll.add{type="frame", name="milestones_settings_inner_flow", direction="vertical", style="milestones_deep_frame_in_shallow_frame"}
    local buttons = panel.add{type="flow", name="milestones_button_flow", direction="horizontal"}
    for _, kind in ipairs({"group", "item", "fluid", "technology", "kill"}) do
        local label = {"milestones.type_" .. kind}
        buttons.add{type="button", tooltip=kind == "group" and {"milestones.settings_add_group"} or {"milestones.settings_add_tooltip", label},
            caption={"", "[img=milestones_icon_" .. kind .. "_black] ", {"milestones.settings_add_something", label}},
            tags={action="milestones_add_setting", type=kind}}
    end
    panel.add{type="button", name="milestones_delete_settings_button", style="red_button", tooltip={"milestones.settings_delete_tooltip"},
        caption={"", "[img=utility/trash] ", {"gui.delete"}}, tags={action="milestones_delete_settings"}}
    start_draft(state, storage.loaded_milestones, storage.current_preset_name, true)
    resize_milestones_editor(player)
    state.outer_frame.force_auto_center()
end

function select_setting(event)
    local state = storage.players[event.player_index]
    local draft = state.settings_draft or capture(state)
    local checkbox = event.element
    local index = row_index(draft, checkbox.parent)
    if not checkbox.state then
        draft.selected[index] = nil
    elseif event.shift and next(draft.selected) then
        local first, last = math.huge, 0
        for i in pairs(draft.selected) do first, last = math.min(i, first), math.max(i, last) end
        if index < first then for i = index, first do draft.selected[i] = true end
        elseif index > last then for i = last, index do draft.selected[i] = true end
        else draft.selected[index] = true end
    else
        if not event.control then draft.selected = {} end
        draft.selected[index] = true
    end
    local children = state.settings_flow.children
    for i = 1, #children, 2 do
        children[i].milestones_settings_checkbox.state = draft.selected[offset(draft) + (i + 1) / 2] or false
    end
    update_buttons(state)
end

function swap_settings(player_index, event)
    local state = storage.players[player_index]
    local draft = state.settings_draft or capture(state)
    local a = row_index(draft, event.element.parent.parent)
    local b = math.max(1, math.min(#draft.rows, a + event.element.tags.direction * (event.shift and 5 or 1)))
    if a == b then return end
    local redraw = draft.legacy or page_of(b) ~= draft.page
    if redraw then capture(state) end
    draft.rows[a], draft.rows[b] = draft.rows[b], draft.rows[a]
    draft.selected[a], draft.selected[b] = draft.selected[b], draft.selected[a]
    if redraw then render(state, b); return end
    local x, y = child_index(draft, a), child_index(draft, b)
    state.settings_flow.swap_children(x, y)
    local children = state.settings_flow.children
    rows.arrows(children[x], a, #draft.rows)
    rows.arrows(children[y], b, #draft.rows)
end

function delete_selected_settings(player_index)
    local state = storage.players[player_index]
    local draft = capture(state)
    local kept = 0
    for i, row in ipairs(draft.rows) do
        if not draft.selected[i] then
            kept = kept + 1
            draft.rows[kept] = row
        end
    end
    for i = #draft.rows, kept + 1, -1 do draft.rows[i] = nil end
    draft.selected = {}
    render(state)
end

function add_setting(player_index, button)
    local state = storage.players[player_index]
    local draft = capture(state)
    local last = 0
    for i in pairs(draft.selected) do last = math.max(last, i) end
    if last == 0 and #draft.rows > 0 then return end
    local row = {type=button.tags.type}
    if row.type == "group" then
        local n = 1
        for i = last, 1, -1 do
            local previous = draft.rows[i]
            if previous.type == "group" then
                n = (tonumber(previous.name:match("(%d+)$")) or 0) + 1
                break
            end
        end
        row.name = "Group " .. n
    else
        row.quantity = 1
    end
    table.insert(draft.rows, last + 1, row)
    local flow = render(state, last + 1)
    if row.type == "group" then
        flow.milestones_settings_group_name.focus()
        flow.milestones_settings_group_name.select_all()
    end
end

function cancel_settings_page(player_index)
    local state = storage.players[player_index]
    close_import_export_page(player_index)
    release_milestones_editor(state)
    build_display_page(game.get_player(player_index))
    state.outer_frame.force_auto_center()
end

local function apply(player, draft, list, origins)
    local preset = draft.preset
    storage.current_preset_name = preset
    storage.default_milestones_snapshot = presets[preset] and preset_loader.defaults(preset) or nil
    storage.loaded_milestones = list -- fresh, schema-normalised copy without draft metadata
    storage.milestones_revision = (storage.milestones_revision or 0) + 1
    initialize_alias_table()
    local backfilled = false
    for name, force in pairs(game.forces) do
        local own = storage.forces[name]
        if own then
            merge_new_milestones(name, list, origins)
            remove_invalid_milestones_for_force(own)
            backfilled = backfill_completion_times(force) or backfilled
            refresh_gui_for_force(force)
        end
    end
    local message = game.is_multiplayer() and player.name ~= "" and {"milestones.message_settings_changed_multiplayer", player.name}
        or {"milestones.message_settings_changed"}
    game.print(backfilled and {"", message, " ", {"milestones.message_settings_backfilled"}} or message)
end

function confirm_settings_page(player_index)
    local player = game.get_player(player_index)
    if not player.admin then player.print{"milestones.message_settings_permission_denied"}; return false end
    if not is_settings_page_visible(player_index) then return false end
    local state = storage.players[player_index]
    local draft = state.settings_draft or capture(state)
    if draft.revision ~= (storage.milestones_revision or 0) then
        player.print{"milestones.message_settings_conflict"}
        return false
    end
    local origins = draft.original and {} or nil
    local list, err = validate_milestones(get_resulting_milestones_array(player_index, origins))
    if not list then player.print(err); return false end
    if draft.preset ~= storage.current_preset_name or not flib_table.deep_compare(storage.loaded_milestones, list) then
        apply(player, draft, list, origins)
    end
    cancel_settings_page(player_index)
    return true
end

function switch_to_milestones_set(source, player_index, name)
    local state = storage.players[player_index]
    if not state.settings_draft then capture(state) end
    start_draft(state, source, name or "Imported", false)
    state.outer_frame.force_auto_center()
end

function preset_dropdown_changed(event)
    local menu = event.element
    if menu.selected_index == 0 then return end
    local name = menu.get_item(menu.selected_index)
    if name ~= "Empty" and not presets[name] then
        game.get_player(event.player_index).print{"milestones.settings_unavailable_preset", name}
        local state = storage.players[event.player_index]
        select_preset(state, (state.settings_draft or capture(state)).preset, false)
        return
    end
    switch_to_milestones_set(preset_loader.defaults(name), event.player_index, name)
end

function reset_preset(player_index)
    local name = get_auto_detected_preset_name() or "Empty"
    switch_to_milestones_set(preset_loader.defaults(name), player_index, name)
end

function is_settings_page_visible(player_index)
    local state = storage.players[player_index]
    return state and state.outer_frame and state.outer_frame.valid and state.outer_frame.visible
        and state.settings_flow and state.settings_flow.valid or false
end

toggle_infinity_button = rows.toggle

local function editor_action(event, action)
    local element = event.element
    if not (element and element.valid and element.tags.action == action) then return false end
    local state = storage.players[event.player_index]
    if not state or state.gui_version ~= 1 then reinitialize_player(event.player_index); return false end
    return is_settings_page_visible(event.player_index)
end

events.on(defines.events.on_gui_click, function(event)
    if not editor_action(event, "milestones_editor_page") then return end
    local state = storage.players[event.player_index]
    local draft = capture(state)
    draft.page = draft.page + event.element.tags.direction
    render(state)
end)

events.on(defines.events.on_gui_checked_state_changed, function(event)
    if editor_action(event, "milestones_quality_mode") then rows.changed(event.element.parent, true) end
end)

events.on(defines.events.on_gui_elem_changed, function(event)
    if editor_action(event, "milestones_change_setting") then rows.changed(event.element.parent, false) end
end)

events.on(defines.events.on_gui_text_changed, function(event)
    if not editor_action(event, "milestones_change_setting_quantity") then return end
    local quantity = tonumber(event.element.text)
    if quantity and quantity < 1 then event.element.text = "1" end
end)
