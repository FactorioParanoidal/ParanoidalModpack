-- The live reading, the native buffer target and the last circuit publication
-- answer different questions. Do not query or change an inventory from here.
local shared = require "scripts.shared"
local M = {}
local L = "pds-interface."

local function signal(unit)
	if unit.signal_conflict then return "wire-conflict" end
	if unit.archive_job then return "wire-frozen" end
	if unit.filter_blocked then return "wire-blocked" end
	if unit.multi then return "multi" end
	local sent = unit.previous_total
	if sent and sent >= 0 then return shared.wire_count(sent) end
end

local function tooltip(unit, s, last)
	local rows = {""}
	if s.is_fluid then
		rows[2] = {L.."fluid-split", shared.format_reading(s.total), shared.format_reading(s.physical), shared.format_volume(s.count, unit.residual)}
		if s.low then rows[#rows+1] = {"", "\n", {L.."volume-tail", shared.format_reading(s.low)}} end
	else
		rows[2] = {"mod-gui.exact-amount-split", shared.format_item_total(s.total, s.low),
			shared.format_exact(s.physical), shared.format_exact(s.count)}
		if not unit.archive_job and unit.comfortable and not unit.output_only and not unit.multi then
			rows[#rows+1] = {"", "\n", {L.."buffer-target", shared.format_exact(unit.comfortable), unit.comfortable / unit.stack_size}}
		end
	end
	if last == "multi" then rows[#rows+1] = {"", "\n", {"pds-quality.signal"}}
	elseif type(last) == "string" then rows[#rows+1] = {"", "\n", {L..last}}
	else
		if last then rows[#rows+1] = {"", "\n", {L.."wire-last", shared.format_exact(last)}} end
		if s.total > shared.wire_limit then rows[#rows+1] = {"", "\n", {L.."wire-limit"}}
		elseif s.is_fluid and s.total ~= math.floor(s.total) then rows[#rows+1] = {"", "\n", {L.."wire-floor"}} end
	end
	return rows
end

function M.update(view, flow, unit, s, present)
	local item, quality, fluid = s.item, s.quality, s.is_fluid
	local changed = view.item ~= item or view.quality_name ~= quality or view.all_qualities ~= (unit.multi ~= nil)
	if changed then
		view.item, view.quality_name, view.all_qualities = item, quality, unit.multi ~= nil
		view.item_name = s.proto.localised_name
		local tier = quality and quality ~= "normal" and prototypes.quality[quality]
		view.material_name = tier and {"", view.item_name, " (", tier.localised_name, ")"} or view.item_name
		if unit.multi then view.material_name = {"", view.item_name, " [img=utility/any_quality]"} end
		present(view, "sprite", flow, "content_sprite", "sprite", (fluid and "fluid/" or "item/") .. item)
		if not fluid then flow.content_sprite.quality = quality end
		present(view, "icon_tip", flow, "content_sprite", "elem_tooltip",
			{type = fluid and "fluid" or quality and "item-with-quality" or "item", name = item, quality = quality})
	end
	if changed or view.total ~= s.total then
		local text = fluid and s.total < 1000 and shared.format_fractional(s.total) or shared.compactify(s.total)
		present(view, "amount", flow, "current_storage", "caption",
			{"", "[font=default-semibold][color=255,230,192]", view.material_name, ":[/color][/font] ", text})
	end
	local last = signal(unit)
	if changed or view.total ~= s.total or view.physical ~= s.physical or view.counter ~= s.count or view.tail ~= s.low
		or view.last_signal ~= last or view.target ~= unit.comfortable or view.output_only ~= unit.output_only
		or view.residual ~= unit.residual or view.frozen ~= (unit.archive_job ~= nil) then
		present(view, "split", flow, "current_storage", "tooltip", tooltip(unit, s, last))
		view.total, view.physical, view.counter, view.tail = s.total, s.physical, s.count, s.low
		view.last_signal, view.target, view.output_only = last, unit.comfortable, unit.output_only
		view.residual, view.frozen = unit.residual, unit.archive_job ~= nil
	end
end

return M
