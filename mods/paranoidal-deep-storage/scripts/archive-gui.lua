local shared = require "scripts.shared"
local archive = require "scripts.archive"
local tiers = require "scripts.quality-stock"
local layout = require "scripts.gui-layout"
local M = {}
local L, width, revision = "pds-archive.", layout.width, 5

local function button(parent, name, text, tags, icon, style)
	local caption = icon and {"", "[img="..icon.."] ", {L..text}} or {L..text}
	local out = parent.add {type="button", name=name, style=style or "button", caption=caption,
		mouse_button_filter={"left"}, tags=tags}
	out.style.size = {layout.action_width,layout.action_height}
	return out
end

local function art(parent, name, sprite, size)
	local out = parent.add {type="sprite", name=name, sprite=sprite, resize_to_sprite=false, ignored_by_interaction=true}
	out.style.size, out.style.stretch_image_to_widget_size = size, true
	return out
end

local function add_press(parent)
	-- Standalone artwork, with the stored material under the jaws. No button padding.
	local image = parent.add{type="flow", name="press_art", direction="horizontal", ignored_by_interaction=true}
	image.style.size, image.style.horizontal_spacing, image.style.vertical_align = 36, 0, "top"
	local material = art(image,"material","",12)
	material.style.left_margin, material.style.top_margin = 16, 17
	art(image,"press","pds-archive-compress",36).style.left_margin = -28
end

local function build(parent, number)
	local tags = {unit_number=number}
	local box = parent.add {type="flow", name="pds_archive", direction="vertical", tags={revision=revision}}
	box.style.vertical_spacing = 4
	box.add{type="line"}.style.width = width
	layout.label(box,"volume").style.font = "default-semibold"
	local summary = box.add{type="flow", name="summary", direction="horizontal"}
	summary.style.horizontal_spacing, summary.style.vertical_align = layout.action_gap, "center"
	add_press(summary)
	local card = summary.add{type="flow", name="card", direction="vertical"}
	card.style.vertical_spacing = 2
	local text_width = width-36-layout.action_gap
	layout.label(card,"headline",nil,text_width).style.font = "default-semibold"
	layout.label(card,"info",nil,text_width).style.font = "default-small"
	local meter = box.add {type="frame", name="meter", direction="vertical", style="inside_shallow_frame"}
	meter.style.width, meter.style.padding = width, 1
	local center = meter.add {type="flow", name="center", direction="horizontal"}
	center.style.width, center.style.horizontal_align = width - 2, "center"
	center.add {type="progressbar", name="fill", value=1}
	layout.label(box,"phase")
	layout.label(box,"confirmation")
	local row = box.add {type="flow", name="actions", direction="horizontal"}
	row.style.horizontal_spacing, row.style.vertical_align = layout.action_gap, "center"
	button(row,"pds_archive_offer","offer-pack",tags)
	button(row,"pds_archive_unpack","offer-unpack",tags,"utility/expand")
	button(row,"pds_archive_dismiss","cancel",tags,"pds-archive-cancel-mark")
	button(row,"pds_archive_confirm","begin-pack",tags,"utility/check_mark_green")
	button(row,"pds_archive_cancel","cancel",tags,"pds-archive-cancel-mark")
	local auto = box.add {type="flow", name="automation", direction="vertical"}
	auto.style.vertical_spacing = 4
	auto.add {type="checkbox", name="pds_archive_auto", state=false, caption={L.."auto"}, tooltip={L.."auto-tip"}, tags=tags}
	local threshold = auto.add {type="flow", name="threshold", direction="horizontal"}
	threshold.style.horizontal_spacing, threshold.style.vertical_align = 8, "center"
	local value = threshold.add {type="textfield", name="pds_archive_threshold", tooltip={L.."auto-entry"}, tags=tags}
	value.style.width = 92
	local units = {}
	for i=1,4 do units[i] = {L.."units-"..i} end
	threshold.add {type="drop-down", name="units", items=units, selected_index=1}.style.width = 114
	button(threshold,"pds_archive_apply","apply",tags,"utility/check_mark_green").style.width = 162
	layout.label(auto,"auto_status").style.font = "default-small"
	return box
end

local function mw(energy)
	return string.format("%.3g", energy * 60 / 1e6)
end

local function editor_values(config)
	return config and config.value or "", config and config.scale or 1
end

function M.editor_stale(row, config)
	local seen = row.tags
	local value, scale = editor_values(config)
	return seen.value ~= value or seen.scale ~= scale or seen.revision ~= (config and config.revision or nil)
end

function M.editor_dirty(row)
	local seen = row.tags
	return seen.scale and (row.pds_archive_threshold.text ~= seen.value or row.units.selected_index ~= seen.scale)
end

function M.sync_editor(row, config, applied, acknowledge)
	local value, scale = editor_values(config)
	if not (applied or M.editor_stale(row, config)) then return end
	if applied or not M.editor_dirty(row) then
		row.pds_archive_threshold.text, row.units.selected_index = value, scale
	elseif not acknowledge then
		return -- A refresh did not author or acknowledge this player's draft.
	end
	row.tags = {value=value, scale=scale, revision=config and config.revision or nil}
end

function M.same_epoch(box, unit)
	return (box.tags.archive_epoch or 0) == (unit.archive_epoch or 0)
end

-- An offer is player intent, not a disposable presentation cache. Its count
-- stays live; its material, quality and job generation must not change.
function M.offer(box, unit)
	local t = box.tags
	if (t.offer == "pack" or t.offer == "unpack") and t.item == unit.item and t.quality == (unit.multi and t.selected or unit.quality) and
		(t.archive_epoch or 0) == (unit.archive_epoch or 0) then return t.offer end
end

function M.set_offer(box, unit, offer)
	local t = box.tags
	if not offer and not t.offer then return end
	t.offer, t.item, t.quality = offer, offer and unit.item, offer and (unit.multi and t.selected or unit.quality)
	box.tags = t
end

local function update_auto(labels, box, unit, sample, config, unlocked, access, present, quality)
	local auto = box.automation
	present(labels,"auto-visible",box,"automation","visible",unlocked or config ~= nil)
	if not unlocked and not config then return end
	local enabled = config and config.enabled or false
	present(labels,"auto-tip",auto,"pds_archive_auto","tooltip",{unit.multi and "pds-quality.auto-tip" or L.."auto-tip"})
	local row = auto.threshold
	M.sync_editor(row, config)
	present(labels,"auto-checked",auto,"pds_archive_auto","state",enabled)
	present(labels,"auto-access",auto,"pds_archive_auto","enabled",unlocked and access)
	present(labels,"threshold-visible",auto,"threshold","visible",enabled)
	present(labels,"threshold-access",row,"pds_archive_threshold","enabled",unlocked and access)
	present(labels,"scale-access",row,"units","enabled",unlocked and access)
	present(labels,"apply-access",row,"pds_archive_apply","enabled",unlocked and access)
	present(labels,"auto-status-visible",auto,"auto_status","visible",enabled or not unlocked)
	if enabled or not unlocked then
		local key, tip = "auto-unset"
		if not unlocked then key = "auto-research"
		elseif config.threshold then key, tip = archive.auto_status(unit, sample, quality) end
		local status = {L..key}
		if config and config.threshold then
			status = {L.."auto-status", shared.format_exact(config.threshold), status}
		end
		present(labels,"auto-status",auto,"auto_status","caption",status)
		present(labels,"auto-status-tip",auto,"auto_status","tooltip",tip and {L..tip} or "")
	end
end

function M.update(view, body, unit, sample, tick, access, present, selected)
	local box = body.pds_archive
	if box and box.tags.revision ~= revision then
		box.destroy();box=nil;view.archive_labels=nil
	end
	local j, force, config = unit.archive_job, unit.entity.force, unit.archive_auto
	local quality = j and j.quality or selected
	local a = tiers.volume(unit, quality)
	local researched = archive.researched(force)
	if not (a or j or researched or config) then
		if box and box.visible then box.visible = false; M.set_offer(box,unit,nil); view.archive_dirty = true end
		return
	end
	box = box or build(body, unit.entity.unit_number)
	local labels = view.archive_labels or {}; view.archive_labels = labels
	local changed = a ~= labels.archive or j ~= labels.job or access ~= labels.access or not M.same_epoch(box, unit)
		or labels.item ~= unit.item or labels.quality ~= quality or researched ~= labels.researched
	local automatic = archive.auto_unlocked(force) == true
	if not changed and automatic == labels.automatic and config == labels.config and not view.archive_dirty and labels.tick and tick - labels.tick < 15 then return end
	labels.archive, labels.job, labels.access, labels.tick, labels.automatic, labels.config = a, j, access, tick, automatic, config
	labels.item, labels.quality, labels.researched = unit.item, quality, researched
	if box.tags.selected ~= quality then
		local tags = box.tags
		tags.selected, tags.offer, tags.item, tags.quality = quality, nil, nil, nil
		box.tags = tags
	end
	view.archive_dirty = nil
	if not box.visible then box.visible = true end
	local operation = M.offer(box,unit)
	if j or not access or not operation or operation == "pack" and not researched then
		M.set_offer(box,unit,nil); operation = nil
	end
	if not M.same_epoch(box, unit) then
		local tags = box.tags
		tags.archive_epoch = unit.archive_epoch
		box.tags = tags
	end
	local function visible(parent, name, on) present(labels, name.."-visible", parent, name, "visible", on) end
	local function caption(parent, name, text) present(labels, name.."-caption", parent, name, "caption", text) end
	local summary = box.summary
	visible(box,"volume",unit.multi ~= nil and quality ~= nil)
	if unit.multi and quality then
		caption(box,"volume",{"pds-quality.archive",{"", "[img=quality/"..quality.."] ", prototypes.quality[quality].localised_name}})
	end
	visible(summary,"card",a ~= nil)
	if a then
		local card = summary.card
		local cold = mw(a.reference * 0.1)
		caption(card,"headline",{L.."card",shared.compactify(a.count)})
		local text = {L.."card-details",archive.date(a.created),cold}
		if a.appended then text = {"", text, "\n", {L.."last-append", archive.date(a.appended)}} end
		caption(card,"info",text)
		present(labels,"card-tip",card,"info","tooltip",{L.."card-tip",shared.format_exact(a.count),
			mw(shared.nominal_power_usage(unit, sample.total, sample.tiers and #sample.tiers.rows)),cold})
	end
	visible(box,"phase",j ~= nil)
	visible(box,"meter",j ~= nil)
	local actions = box.actions
	local offer = not j and operation ~= nil
	visible(actions,"pds_archive_cancel",j ~= nil and not j.reopen)
	present(labels,"can-cancel",actions,"pds_archive_cancel","enabled",access)
	visible(actions,"pds_archive_offer",not j and not offer and researched == true)
	visible(actions,"pds_archive_unpack",not j and not offer and a ~= nil)
	present(labels,"press-material",summary.press_art,"material","sprite",sample.proto and "item/"..sample.item or "")
	if not j and not offer then
		-- Both the idle form and the confirmation only check availability.
		local pack, pack_why = archive.available(unit,"pack",sample,quality)
		present(labels,"can-pack",actions,"pds_archive_offer","enabled",access and pack==true)
		present(labels,"pack-tip",actions,"pds_archive_offer","tooltip",{L..(pack_why or "offer-pack")})
		if a then
			local unpack, unpack_why = archive.available(unit,"unpack",sample,quality)
			present(labels,"can-unpack",actions,"pds_archive_unpack","enabled",access and unpack==true)
			present(labels,"unpack-tip",actions,"pds_archive_unpack","tooltip",{L..(unpack_why or "offer-unpack")})
		end
	end
	if j then
		local part = j.operation == "pack" and 1-j.progress or j.progress
		local pixels = math.floor((width-2) * part + 0.5)
		if labels.pixels ~= pixels then
			local fill = box.meter.center.fill
			fill.visible = pixels > 0
			if pixels > 0 then fill.style.width = pixels end
			labels.pixels = pixels
		end
		local tip
		if j.reopen then
			caption(box,"phase",{L..(j.reopen.completed and "reopen" or "reopen-cancel")})
			tip = {L.."reopen-tip"}
		else
			local power = not (j.source and j.source.valid) and "source-missing" or
				(j.supply == 0 and "stalled" or (j.supply < 0.99 and "slow" or "working"))
			caption(box,"phase",{L.."phase-"..j.operation,math.floor(j.progress*100)})
			-- A lower bound in work ticks, including any partially paid tick.
			local left = math.max(0, math.ceil((j.ticks-j.index)/60))
			tip = {"",{L.."phase-tip",{L..power},mw(j.report_need or j.need)},"\n",
				{L.."work-left",shared.format_exact(math.floor(left/60)),string.format("%02d",left%60)}}
		end
		present(labels,"phase-tip",box,"phase","tooltip",tip)
		present(labels,"meter-tip",box,"meter","tooltip",tip)
	end
	visible(box,"confirmation",offer)
	visible(actions,"pds_archive_dismiss",offer)
	visible(actions,"pds_archive_confirm",offer)
	if offer then
		local available, reason, amount = archive.available(unit,operation,sample,quality)
		caption(actions,"pds_archive_confirm",{"", "[img=utility/check_mark_green] ", {L.."begin-"..operation}})
		present(labels,"can-confirm",actions,"pds_archive_confirm","enabled",access and available==true)
		if available then
			local count = operation=="pack" and amount or a.count
			caption(box,"confirmation",{L.."confirm-"..operation,shared.format_exact(count)})
		else caption(box,"confirmation",{L..reason}) end
	end
	update_auto(labels,box,unit,sample,config,automatic,access,present,quality)
end

return M
