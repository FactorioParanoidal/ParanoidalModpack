-- The picker borrows the filter panel's space. It never replaces player.opened.
local presets = require("controls.turret-priority-presets")
local M = {}
local P = "pd_tpg_preset_"
local L = "paranoidal-turret-groups.preset-"
local function row(parent, name)
	local r = parent.add{type = "flow", direction = "horizontal", name = name}
	r.style.horizontal_spacing = 4
	r.style.vertical_align = "center"
	return r
end

local function text(parent, caption, width, style)
	local label = parent.add{type = "label", caption = caption, style = style}
	label.style.width = width
	label.style.single_line = false
	return label
end

local function button(parent, action, caption, width, style, tags)
	local b = parent.add{type = "button", name = P .. action, caption = caption, style = style,
		tags = tags, mouse_button_filter = {"left"}}
	b.style.width = width
	return b
end

local function tool(parent, action, sprite, tags)
	local b = parent.add{type = "sprite-button", name = P .. action, style = "tool_button",
		sprite = "utility/" .. sprite, tooltip = {L .. action}, tags = tags, mouse_button_filter = {"left"}}
	b.style.width = 28
	return b
end

local function title(group)
	return {"", "[img=item/" .. group.item .. "]  ", group.name}
end

local function reference(group)
	return group and {id = group.id, version = group.version} or {}
end

local function changed(group, turret, list)
	if group.ignore ~= turret.ignore_unprioritised_targets or #group.targets ~= #list then return true end
	for i, name in ipairs(list) do
		if name ~= group.targets[i] then return true end
	end
	return false
end

function M.build(frame, body)
	local bar = row(body, P .. "bar")
	button(bar, "open", {L .. "none"}, 200).style.horizontal_align = "left"
	tool(bar, "publish", "check_mark")
	frame.add{type = "flow", name = P .. "picker", direction = "vertical", visible = false}
end

function M.close(frame)
	local picker = frame[P .. "picker"]
	if picker and picker.visible then
		picker.visible = false
		picker.clear()
	end
end

function M.update(body, turret, width, list)
	local group = presets.current(turret)
	local bar = body[P .. "bar"]
	local open, publish = bar[P .. "open"], bar[P .. "publish"]
	local dirty = group and changed(group, turret, list)
	open.tags = {width = width}
	open.style.width = group and width - 32 or width
	open.caption = not group and {"", "[img=utility/preset]  ", {L .. "none"}}
		or dirty and {L .. "draft", title(group)} or title(group)
	open.tooltip = group and {L .. "bound", title(group), table_size(group.members)} or {L .. "choose"}
	publish.visible = group ~= nil
	publish.tags = reference(group)
	publish.sprite = dirty and "utility/check_mark_green" or "utility/check_mark"
end

local function entries(picker, turret, query)
	local list = picker[P .. "list"]
	list.clear()
	local w, active = picker.tags.width - 20, presets.current(turret)
	local matches = presets.list(turret, query)
	for _, group in ipairs(matches) do
		local r = row(list)
		local tags = reference(group)
		local pick = button(r, "select", title(group), w - 64, nil, tags)
		pick.style.horizontal_align = "left"
		pick.toggled = group == active
		pick.tooltip = {L .. "select", title(group), table_size(group.members), #group.targets}
		tool(r, "edit", "rename_icon", tags)
		tool(r, "remove", "trash", tags)
	end
	if #matches == 0 then text(list, {L .. (query == "" and "empty" or "no-match")}, w) end
end

local function view(picker, turret, action, group)
	local w = picker.tags.width
	picker.clear()
	local header = row(picker)
	text(header, {L .. action .. "-title"}, w - 32, "caption_label")
	tool(header, "close", "close")
	if action == "open" then
		local r = row(picker)
		local icon = r.add{type = "sprite", sprite = "utility/search", tooltip = {L .. "search"}}
		icon.style.width, icon.style.height = 20, 20
		local field = r.add{type = "textfield", name = P .. "search", tooltip = {L .. "search"}}
		field.style.width = w - 56
		tool(r, "new", "add")
		local current = presets.current(turret)
		if current then
			button(picker, "unlink", {L .. "unlink"}, w, nil, reference(current)).tooltip = {L .. "unlink-tip"}
		end
		local list = picker.add{type = "scroll-pane", name = P .. "list", style = "naked_scroll_pane",
			horizontal_scroll_policy = "never", vertical_scroll_policy = "auto"}
		list.style.width, list.style.maximal_height = w, 320
		entries(picker, turret, "")
		field.focus()
		return
	end
	local tags = reference(group)
	if action == "new" or action == "edit" then
		local r = row(picker, P .. "editor")
		r.add{type = "choose-elem-button", name = P .. "item", elem_type = "item",
			item = group and group.item or "gun-turret", tooltip = {L .. "item"}}
		local field = r.add{type = "textfield", name = P .. "name", text = group and group.name or "", tags = tags}
		field.style.width = w - 44
		text(picker, {L .. action .. "-hint"}, w)
		local error_label = text(picker, {L .. "invalid"}, w)
		error_label.name = P .. "error"
		error_label.visible = false
		field.focus()
		field.select_all()
	else
		tags.members = table_size(group.members)
		text(picker, {L .. action .. "-hint", title(group), tags.members}, w)
	end
	local actions = row(picker)
	button(actions, "back", {L .. "cancel"}, (w - 4) / 2)
	button(actions, "do_" .. action, {L .. action .. "-ok"}, (w - 4) / 2,
		action == "remove" and "red_button" or "green_button", tags)
end

local function save(picker, turret, group)
	local r = picker[P .. "editor"]
	local name = r[P .. "name"].text:match("^%s*(.-)%s*$")
	local item = r[P .. "item"].elem_value
	local reason
	if not item or not presets.valid_name(name) then
		reason = "invalid"
	elseif presets.name_taken(turret, name, group) then
		reason = "duplicate"
	end
	if reason then
		local warning = picker[P .. "error"]
		warning.caption, warning.visible = {L .. reason}, true
		return false
	end
	if group then presets.rename(group, name, item) else presets.create(turret, name, item) end
	return true
end

function M.install(on, opened, frame_of, refresh, confirm_order)
	local function handle(e)
		local el = e.element
		if not (el and el.valid and el.name:sub(1, #P) == P) then return end
		local player = game.get_player(e.player_index)
		local turret = opened(player)
		local frame = frame_of(player)
		if not (turret and frame and frame.valid and player.force == turret.force) then return end
		local picker, body = frame[P .. "picker"], frame.pd_tpg_body
		local action, tags = el.name:sub(#P + 1), el.tags
		if e.name == defines.events.on_gui_text_changed then
			if action == "search" and picker.visible then entries(picker, turret, el.text) end
			return
		elseif e.name == defines.events.on_gui_confirmed then
			if action ~= "name" then return end
			action = tags.id and "do_edit" or "do_new"
		elseif el.type ~= "button" and el.type ~= "sprite-button" then return end
		local group = presets.get(turret, tags.id)
		if tags.id and (not group or group.version ~= tags.version) then refresh(player) return end
		if action == "open" or action == "publish" then
			if not body.visible then return end
			if action == "publish" and (not group or presets.current(turret) ~= group or not confirm_order(player, turret, true)) then
				refresh(player)
				return
			end
			picker.tags = {unit = turret.unit_number, width = body[P .. "bar"][P .. "open"].tags.width}
			body.visible, picker.visible = false, true
			view(picker, turret, action, group)
			return
		end
		if not picker.visible or picker.tags.unit ~= turret.unit_number then return end
		-- The confirmation is for the shown population and the source order
		-- observed when it was opened, not subsequent edits by another player.
		if action == "do_publish" or action == "do_remove" then
			if not group or tags.members ~= table_size(group.members)
				or (action == "do_publish" and not confirm_order(player, turret)) then
				refresh(player)
				return
			end
		end
		if action == "new" or action == "edit" or action == "remove" then
			view(picker, turret, action, group)
			return
		elseif action == "back" then
			view(picker, turret, "open")
			return
		elseif action == "do_new" or action == "do_edit" then
			if not save(picker, turret, group) then return end
		elseif action == "select" then
			presets.assign(turret, group)
		elseif action == "unlink" and presets.current(turret) == group then
			presets.assign(turret, nil)
		elseif action == "do_publish" and presets.current(turret) == group then
			presets.publish(turret, group)
		elseif action == "do_remove" then
			presets.delete(group)
		end
		refresh(player)
		if group and (action == "do_edit" or action == "do_publish" or action == "do_remove") then
			for _, other in pairs(game.connected_players) do
				local f = other ~= player and frame_of(other)
				local bar = f and f.pd_tpg_body and f.pd_tpg_body[P .. "bar"]
				if bar and f.pd_tpg_body.visible and bar[P .. "publish"].tags.id == group.id then refresh(other) end
			end
		end
	end
	on(defines.events.on_gui_click, handle)
	on(defines.events.on_gui_text_changed, handle)
	on(defines.events.on_gui_confirmed, handle)
end

return M
