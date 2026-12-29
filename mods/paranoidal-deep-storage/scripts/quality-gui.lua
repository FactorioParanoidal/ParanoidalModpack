-- Quantities are shared observations. Page, selection and pending confirmations
-- belong to this window only; changing them must not redirect another player.
local stock = require "scripts.quality-stock"
local shared = require "scripts.shared"
local item_unit = require "scripts.item-unit"
local layout = require "scripts.gui-layout"
local M = {}
local L, width, page_size = "pds-quality.", layout.width, 5

local function flow(parent, name)
	local f = parent.add{type="flow", name=name, direction="horizontal"}
	f.style.horizontal_spacing, f.style.vertical_align = 4, "center"
	return f
end

local function number(parent, name, caption)
	local label = layout.label(parent, name, caption, 90)
	label.style.horizontal_align, label.style.single_line = "right", true
	return label
end

local function tier_name(q)
	return {"", "[img=quality/"..q.."] ", prototypes.quality[q].localised_name}
end

local function button(parent, name, text, w, style)
	local b = parent.add{type="button", name=name, caption=text, style=style or "button", mouse_button_filter={"left"}}
	b.style.size = {w, 28}
	return b
end

function M.build(body)
	local top = flow(body, "quality_header")
	button(top, "pds_q_toggle", {"", "[img=utility/any_quality] ", {L.."toggle"}}, 178)
	layout.label(top,"summary",nil,width-182).style.font = "default-small"
	local panel = body.add{type="flow",name="quality_panel",direction="vertical",visible=false}
	panel.style.vertical_spacing = 4
	local output = flow(panel, "output")
	layout.label(output, "title", {L.."priority"}, 116).style.font = "default-semibold"
	local options = {}
	for i, mode in ipairs(stock.modes) do options[i] = {L..mode} end
	output.add{type="drop-down", name="pds_q_policy", items=options, selected_index=1,
		tooltip={L.."priority-tip"}}.style.width = width-120
	layout.label(panel, "pinned").style.font = "default-small"
	local header = flow(panel,"header")
	layout.label(header,"title",{L.."tier"},width-188).style.font = "default-semibold"
	number(header,"active",{L.."active"}).style.font = "default-semibold"
	number(header,"cold",{L.."cold"}).style.font = "default-semibold"
	for i=1,page_size do
		local row = flow(panel, "row"..i)
		button(row, "pds_q_row", "", width-188, "list_box_item").style.horizontal_align = "left"
		number(row, "active")
		number(row, "cold")
	end
	local pages = flow(panel, "pages")
	button(pages, "pds_q_back", "<", 40, "tool_button")
	layout.label(pages, "current", nil, width-88).style.horizontal_align = "center"
	button(pages, "pds_q_next", ">", 40, "tool_button")
	panel.add{type="line"}.style.width = width
	local selection = flow(panel, "selection")
	layout.label(selection, "title", {L.."selection"}, 102).tooltip = {L.."selection-tip"}
	selection.add{type="drop-down", name="pds_q_select", items={}, tooltip={L.."selection-tip"}}.style.width = width-146
	selection.add{type="sprite-button", name="pds_q_pin", style="tool_button", sprite="utility/bookmark",
		tooltip={L.."pin"}, mouse_button_filter={"left"}}.style.size = {36,28}
end

-- Cache only membership and order. Counts still come from this refresh and
-- never authorise an action. Finishing a cold operation changes archive_epoch.
local function choices(view, unit, snapshot, control)
	local old = view.choices
	if old and old.epoch == unit.archive_epoch and old.pin == unit.multi.pin and old.lock == unit.quality
		and old.count == #snapshot.rows then
		local same = true
		for _, row in ipairs(snapshot.rows) do
			if not old.live[row.quality] then same = false; break end
		end
		if same then return old end
	end
	local names, extra = stock.qualities(), nil
	local function include(q)
		if q and prototypes.quality[q] and prototypes.quality[q].hidden then
			extra = extra or {}
			extra[q] = true
		end
	end
	include(unit.quality)
	include(unit.multi.pin)
	for _, row in ipairs(snapshot.rows) do include(row.quality) end
	if unit.archive then for q in pairs(unit.archive.volumes) do include(q) end end
	local key = ""
	if extra then
		names = {}
		for q, prototype in pairs(prototypes.quality) do
			if not prototype.hidden or extra[q] then names[#names+1] = q end
			if extra[q] then key = key.."/"..q end
		end
	end
	if view.menu ~= key then
		local items = {}
		for i,q in ipairs(names) do items[i] = tier_name(q) end
		control.items, control.tags = items, {names=names}
		view.menu = key
	end
	local entries, index, live = {}, {}, {}
	local volumes = unit.archive and unit.archive.volumes
	for i, q in ipairs(names) do
		index[q] = i
		if snapshot.by[q] then live[q] = true end
		if live[q] or volumes and volumes[q] then entries[#entries+1] = q end
	end
	view.choices = {entries=entries, index=index, live=live, count=#snapshot.rows,
		epoch=unit.archive_epoch, pin=unit.multi.pin, lock=unit.quality}
	return view.choices
end

-- A second operator can reset, rebind or switch the unit between two frames.
-- Validate the actual displayed intent, never a disposable Lua view cache.
function M.current(tags, unit)
	return tags.stock_item == unit.item and tags.stock_quality == unit.quality
		and tags.stock_multi == (unit.multi ~= nil) and tags.stock_epoch == (unit.archive_epoch or 0)
end

function M.selected(root, unit)
	if not unit.multi then return unit.quality end
	local q = root.tags.selected_quality
	if q and prototypes.quality[q] then return q end
end

local function show_count(view, row, id, key, count, low, present)
	local previous = view[id]
	if previous and previous[1] == count and previous[2] == low then return end
	present(view, id.."-n", row, key, "caption", count > 0 and shared.compactify(count) or "—")
	present(view, id.."-tip", row, key, "tooltip", shared.format_item_total(count,low))
	view[id] = {count,low}
end

function M.update(root, view, unit, sample, access, present)
	local body, m = view.body, unit.multi
	local top, panel = body.quality_header, body.quality_panel
	local can_edit = access and not unit.archive_job
	local on = m ~= nil
	local unlocked = not on and stock.unlocked(unit.entity.force)
	local allowed = on and stock.single(unit, sample.tiers) or unlocked and not unit.output_only
	local tags = root.tags
	if not M.current(tags, unit) then
		if tags.stock_epoch ~= nil and (tags.stock_item ~= unit.item or tags.stock_multi ~= on or tags.stock_quality ~= unit.quality) then
			tags.selected_quality, tags.quality_page = nil, nil
		end
		tags.stock_item, tags.stock_quality = unit.item, unit.quality
		tags.stock_multi, tags.stock_epoch = on, unit.archive_epoch or 0
		root.tags = tags
	end
	present(view,"toggle-access",top,"pds_q_toggle","enabled",can_edit and allowed == true)
	present(view,"toggle-state",top,"pds_q_toggle","toggled",on)
	present(view,"toggle-tip",top,"pds_q_toggle","tooltip",{L..(on and "disable-tip" or unlocked and "enable-tip" or "locked")})
	present(view,"panel",body,"quality_panel","visible",on and sample.proto ~= nil)
	if not (on and sample.proto) then
		view.choices, view.surcharge = nil, nil
		if tags.selected_quality or tags.quality_page then
			tags.selected_quality, tags.quality_page = nil, nil
			root.tags = tags
		end
		present(view,"q-summary",top,"summary","caption",{L..(on and "waiting" or unlocked and "single" or "locked")})
		present(view,"q-summary-tip",top,"summary","tooltip",{L.."enable-tip"})
		return unit.quality
	end
	local snapshot = sample.tiers
	local n = unit.power_tiers or #snapshot.rows
	local surcharge = unit.power_surcharge or 0
	if view.surcharge ~= surcharge or view.charged ~= n then
		present(view,"q-summary",top,"summary","caption",{L.."surcharge",n,string.format("%.3g",surcharge*60/1e6)})
		present(view,"q-summary-tip",top,"summary","tooltip",{L.."surcharge-tip"})
		view.surcharge, view.charged = surcharge, n
	end
	local picker = panel.selection.pds_q_select
	local menu = choices(view,unit,snapshot,picker)
	local selected = menu.index[tags.selected_quality] and tags.selected_quality or unit.quality
	local entries, index = menu.entries, menu.index[selected] or 0
	local volumes = unit.archive and unit.archive.volumes
	local pages = math.max(1,math.ceil(#entries/page_size))
	local page = math.min(pages, tags.quality_page or 1)
	if tags.selected_quality ~= selected or tags.quality_page ~= page then
		tags.selected_quality, tags.quality_page = selected, page
		root.tags = tags
	end
	if picker.selected_index ~= index then picker.selected_index = index end
	local policy = stock.mode_index(m.mode)
	if panel.output.pds_q_policy.selected_index ~= policy then panel.output.pds_q_policy.selected_index = policy end
	present(view,"q-policy-access",panel.output,"pds_q_policy","enabled",can_edit)
	present(view,"q-pin-access",panel.selection,"pds_q_pin","enabled",can_edit)
	present(view,"q-pin-state",panel.selection,"pds_q_pin","toggled",m.mode == "fixed" and selected == m.pin)
	present(view,"q-fixed",panel,"pinned","visible",m.mode == "fixed")
	if m.mode == "fixed" then present(view,"q-pin",panel,"pinned","caption",{L.."pinned",tier_name(m.pin)}) end
	for i=1,page_size do
		local key = "row"..i
		local row, q = panel[key], entries[(page-1)*page_size+i]
		present(view,key.."-visible",panel,key,"visible",q ~= nil)
		if q then
			local live, cold = snapshot.by[q], volumes and volumes[q]
			if view[key] ~= q or view[key.."-on"] ~= (selected == q) then
				row.pds_q_row.tags = {quality=q}
				row.pds_q_row.caption = selected == q and {"", "[img=utility/check_mark] ",tier_name(q)} or tier_name(q)
				row.pds_q_row.tooltip = tier_name(q)
				view[key] = q
			end
			present(view,key.."-on",row,"pds_q_row","toggled",selected == q)
			show_count(view,row,key.."-a","active",live and live.total or 0,live and live.low,present)
			show_count(view,row,key.."-c","cold",cold and cold.count or 0,nil,present)
		end
	end
	present(view,"q-head",panel,"header","visible",#entries>0)
	present(view,"q-pages",panel,"pages","visible",pages>1)
	if pages>1 then
		present(view,"q-back",panel.pages,"pds_q_back","enabled",page>1)
		present(view,"q-next",panel.pages,"pds_q_next","enabled",page<pages)
		present(view,"q-page",panel.pages,"current","caption",page.." / "..pages)
	end
	return selected
end

function M.action(root, unit, element, access)
	local body, name, tags = layout.body(root), element.name, root.tags
	local panel, m = body.quality_panel, unit.multi
	if not M.current(tags,unit) then return end
	if element == body.quality_header.pds_q_toggle then
		if access then item_unit.set_multi(unit, not m) end
		return
	end
	if not (m and unit.item) then return end
	if element == panel.pages.pds_q_back or element == panel.pages.pds_q_next then
		tags.quality_page = math.max(1, (tags.quality_page or 1) + (name == "pds_q_next" and 1 or -1))
		root.tags = tags
	elseif element == panel.selection.pds_q_select or name == "pds_q_row" and element.parent.parent == panel then
		local choice = element.tags
		local q = choice.quality or choice.names and choice.names[element.selected_index]
		if q and prototypes.quality[q] then tags.selected_quality = q; root.tags = tags end
	elseif access and not unit.archive_job and (element == panel.output.pds_q_policy or element == panel.selection.pds_q_pin) then
		local mode = name == "pds_q_pin" and "fixed" or stock.modes[element.selected_index]
		if not mode then return end
		local pin = mode == "fixed" and M.selected(root,unit) or nil
		if mode == "fixed" and not pin then return end
		m.mode, m.pin = mode, pin
		-- A policy change isn't an authorised power bypass. The next ordinary visit applies it.
	end
end

return M
