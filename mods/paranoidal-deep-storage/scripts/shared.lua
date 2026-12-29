-- Helpers shared by the item and the fluid memory units.

local amount = require "scripts.amount"
local floor = math.floor
local min = math.min
local ceil = math.ceil

local M = {}

-- One scheduler for both kinds: every unit is updated once per update_rate * update_slots ticks.
M.update_rate = 15
M.update_slots = 4
-- Physical chest size of every item unit, whatever its quality (quality lowers power usage instead).
M.buffer_slots = 300
-- Stacks kept in the chest of the plain unit for inserters; the rest lives in the counter.
M.comfortable_slots = 150
-- The active and cold counters share a single exact integer range: mining joins them in one tag.
M.max_item_count = amount.boundary - 1
function M.item_room(unit)
	return math.max(0, M.max_item_count - (unit.archive and unit.archive.count or 0) - unit.count)
end

-- Keep an unrepresentable imported party separate rather than rounding it or issuing a partial copy.
function M.retain_stock(entity, payload, reason)
	local conflicts = storage.pds_stock_conflicts or {}
	storage.pds_stock_conflicts = conflicts
	local id = entity.unit_number
	local list = conflicts[id] or {}
	conflicts[id] = list
	list[#list+1] = {surface=entity.surface.name, position=entity.position, payload=payload, reason=reason}
	log("Memory unit "..id..": "..reason.."; retained in storage.pds_stock_conflicts")
	game.print{"mod-gui.memory-stock-conflict", id}
end

-- Native fluid exchange and manual reset tolerance; not a balance write-off.
M.epsilon = 0.001

M.power_setting = "memory-unit-power-usage"
M.indicators_setting = "pds-world-indicators"

local show_indicators
function M.reset_indicators()
	show_indicators = nil
	storage.pds_warning_hides = nil -- the caller clears render objects on disable/configuration change
end
function M.indicators_enabled()
	if show_indicators == nil then show_indicators = settings.global[M.indicators_setting].value end
	return show_indicators
end

local function compact_value(n)
	-- The circuit signal deliberately uses floor; a nonempty Alt label must not.
	if n > 0 and n < 1 then return 1, M.format_fractional(n) end
	-- The locale has seven groups, up to 999.9 quintillion.
	if n >= 1e21 then return 1, string.format("%.5g", n) end
	n = floor(n)

	local suffix = 1
	local new
	while n >= 1000 do
		new = floor(n / 100) / 10
		if n == new then
			return "infinity"
		else
			n = new
		end
		suffix = suffix + 1
	end

	return suffix, n
end

local function compact_text(suffix, n)
	if n and suffix ~= 1 and floor(n) == n then n = tostring(n) .. ".0" end
	return {"big-numbers." .. suffix, n}
end

function M.compactify(n) return compact_text(compact_value(n)) end

-- Exact amount with digit groups: 1 234 567.
function M.format_exact(n)
	n = floor(n)
	if n >= 1e21 then return string.format("%.17g", n) end
	local digits = string.format("%.0f", n)
	local grouped = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (grouped:gsub("^ ", ""))
end

-- Above the safe integer range, the native part is still an exact uint32.
-- Add the low word separately so one more physical item is not lost to rounding.
function M.format_item_total(total, low)
	if not low then return M.format_exact(total) end
	-- 2^53 = 9 007 199 254 × 10^6 + 740 992. Subtract it before adding low.
	local lo = 740992 + (total - amount.boundary) + low
	return M.format_exact(9007199254 + floor(lo/1000000)) .. string.format(" %03d %03d",floor(lo/1000)%1000,lo%1000)
end

-- Use a shorter decimal only if it round-trips. Captions and trends can still
-- use the compact format; a numeric projection and its tooltip must agree.
function M.format_reading(n)
	if n < 0 then return "-" .. M.format_reading(-n) end
	if n == floor(n) then return M.format_exact(n) end
	local text = string.format("%.15g", n)
	if tonumber(text) ~= n then text = string.format("%.17g", n) end
	local whole, fraction = text:match("^(%d+)(%.%d+)$")
	if whole then return M.format_exact(tonumber(whole)) .. fraction end
	return text
end

-- The stored residue and the rounding error of the active sum are not
-- interchangeable. Attach a correction to the quantity that actually owns it.
function M.format_volume(n, low)
	if not low or low == 0 then return M.format_reading(n) end
	return M.format_reading(n) .. (low < 0 and " − " or " + ") .. M.format_reading(math.abs(low))
end

-- For liquids and rates: keep small fractions instead of showing a positive reading as zero.
function M.format_fractional(n)
	if n >= 1e15 then return M.format_reading(n) end
	if n>0 and n<0.001 then return string.format("%.5g", n) end
	local a, b = string.format("%.3f", n):match("^(%d+)%.(%d+)$")
	if not a then return string.format("%.5g", n) end
	b = b:gsub("0+$", "")
	return M.format_exact(tonumber(a)) .. (b ~= "" and "." .. b or "")
end

local function get_render(id)
	if not id then return nil end
	local object = rendering.get_object_by_id(id)
	if object and object.valid then return object end
	return nil
end
M.get_render = get_render

function M.destroy_render(id)
	local object = get_render(id)
	if object then object.destroy() end
end

-- Alt-mode amount. The rounded text changes far less often than the amount: it is written only when it differs
-- from the one shown (unit_data.shown), the render object is looked up only then.
function M.update_display_text(unit_data, total)
	if not M.indicators_enabled() then return end
	local suffix, number = compact_value(total)
	if unit_data.text and unit_data.shown_suffix == suffix and unit_data.shown_number == number then return end
	local text = compact_text(suffix, number)
	local object = get_render(unit_data.text)
	if object then
		object.text = text
	else
		local entity = unit_data.entity
		unit_data.text = rendering.draw_text {
			surface = entity.surface,
			target = entity,
			text = text,
			alignment = "center",
			scale = 1.5,
			only_in_alt_mode = true,
			color = {r = 1, g = 1, b = 1}
		}.id
	end
	unit_data.shown_suffix, unit_data.shown_number = suffix, number
end

function M.clear_display_text(unit_data)
	M.destroy_render(unit_data.text)
	unit_data.text, unit_data.shown_suffix, unit_data.shown_number = nil, nil, nil
	unit_data.shown = nil -- pre-suffix cache in old saves
end

local function control_section(combinator)
	local control = combinator.get_or_create_control_behavior()
	return control.get_section(1) or control.add_section()
end

M.wire_limit = 2147483647
local function wire_count(total) return min(M.wire_limit, floor(total)) end
M.wire_count = wire_count

-- Never edit a section controlled by another script or a shared logistic group.
local function own_slot(section)
	if not (section and section.is_manual) then return false end
	local group = section.group
	return not group or group == ""
end

local function matches_signal(section, kind, name, quality, count, index)
	local slot = section.get_slot(index or 1)
	local value = slot and slot.value
	return type(value) == "table" and slot.min == count and slot.max == count and (value.type or "item") == kind
		and value.name == name and value.quality == quality
		and value.comparator == "=" and not slot.import_from and not slot.minimum_delivery_count
		and (not slot.request_from or slot.request_from == "planet")
end

-- A cached count alone cannot prove a slot survived an external edit. Build
-- the native filter only on an actual write, including a forced publication.
local function put_signal(combinator, kind, name, quality, count, duplicate)
	local section = control_section(combinator)
	if not own_slot(section) then return false end
	if duplicate and matches_signal(section, kind, name, quality, count) then return true end
	local existing = section.set_slot(1, {value={type=kind, name=name, quality=quality}, min=count, max=count})
	return existing == nil or (existing == 1 and matches_signal(section, kind, name, quality, count))
end

-- A manual section can be shared externally. Only reclaim the prefix written
-- by this unit, including before switching back to one signal or freezing it.
local function clear_prefix(unit, section)
	for i = #unit.quality_signals, 1, -1 do
		if section.get_slot(i).value then section.clear_slot(i) end
	end
	unit.quality_signals = nil
end

function M.clear_qualities(unit)
	if not unit.quality_signals then return true end
	local wire = unit.combinator
	if not (wire and wire.valid) then return false end
	local section = control_section(wire)
	if not own_slot(section) then return false end
	clear_prefix(unit, section)
	return true
end

function M.publish_qualities(unit, rows, total, force)
	local sent = unit.quality_signals
	local rebuild = unit.previous_total == nil or not sent or #sent ~= #rows
	local changed = false
	if not rebuild then
		for i, row in ipairs(rows) do
			if sent[i].quality ~= row.quality then rebuild = true; break end
			if sent[i].count ~= wire_count(row.total) then changed = true end
		end
	end
	if not rebuild and not changed and not force and not unit.signal_conflict then return end
	local section = control_section(unit.combinator)
	if not own_slot(section) then unit.signal_conflict = true; return end
	if not rebuild and (force or unit.signal_conflict) then
		-- A service visit verifies the native slots. Keep an intact section
		-- intact, but repair edits even when the cached counts have not changed.
		if #sent == 0 then rebuild = section.get_slot(1).value ~= nil end
		for i, old in ipairs(sent) do
			if not matches_signal(section, "item", unit.item, old.quality, old.count, i) then
				rebuild = true
				break
			end
		end
		if not rebuild and not changed then unit.signal_conflict = nil; return end
	end
	if not rebuild then
		-- A busy belt usually changes a single amount, not the set of tiers.
		for i, row in ipairs(rows) do
			local n = wire_count(row.total)
			if sent[i].count ~= n then
				section.clear_slot(i)
				local existing = section.set_slot(i, {value={type="item",name=unit.item,quality=row.quality},min=n,max=n})
				if existing then unit.signal_conflict = true; unit.previous_total = nil; return end
				sent[i].count = n
			end
		end
		unit.previous_total, unit.signal_conflict = total, nil
		return
	end
	-- Do not overwrite another script's extra slots. Rebuild the owned prefix
	-- together: moving a quality to an occupied index can otherwise collide.
	for i = math.max(1, sent and #sent or 0) + 1, #rows do
		if section.get_slot(i).value then unit.signal_conflict = true; return end
	end
	if sent then clear_prefix(unit, section) end
	if (not sent or #sent == 0) and section.get_slot(1).value then section.clear_slot(1) end
	local next_sent = {}
	unit.signal_conflict = nil
	for i, row in ipairs(rows) do
		local count = wire_count(row.total)
		local existing = section.set_slot(i, {value={type="item", name=unit.item, quality=row.quality}, min=count, max=count})
		if existing then unit.signal_conflict = true; break end
		next_sent[i] = {quality=row.quality, count=count}
	end
	unit.quality_signals, unit.previous_total = next_sent, total
end

function M.publish_signal(unit, kind, name, quality, total, force)
	if unit.quality_signals then M.clear_qualities(unit) end
	local previous, count = unit.previous_total, wire_count(total)
	-- The saved sentinel identifies the archive's busy signal, not one item.
	local frozen = kind == "virtual"
	local duplicate = not force and previous and (frozen and previous == -1 or not frozen and wire_count(previous) == count)
	unit.signal_conflict = not put_signal(unit.combinator, kind, name, quality, count, duplicate) or nil
	unit.previous_total = frozen and -1 or total
end

function M.clear_combinator(combinator)
	-- An absent section cannot be publishing a stale signal. Do not create one to clear it.
	if not (combinator and combinator.valid) then return false end
	local control = combinator.get_control_behavior()
	local section = control and control.get_section(1)
	if not section then return true end
	if not own_slot(section) then return false end
	if section.get_slot(1).value then section.clear_slot(1) end
	return true
end

local power_usages = {
	["0W"] = 0,
	["60kW"] = 1000,
	["180kW"] = 3000,
	["300kW"] = 5000,
	["480kW"] = 8000,
	["600kW"] = 10000,
	["1.2MW"] = 20000,
	["2.4MW"] = 40000,
	["3.6MW"] = 40000 / 2.4 * 3.6,
	["5MW"] = 40000 / 2.4 * 5,
	["10MW"] = 40000 / 2.4 * 10,
	["20MW"] = 40000 / 2.4 * 20,
	["50MW"] = 40000 / 2.4 * 50,
}

-- The setting is read once and reset when it changes (deterministic: every peer reads the same value).
local multiplier
function M.reset_power_multiplier() multiplier = nil end
local function power_multiplier()
	if not multiplier then
		multiplier = power_usages[settings.global[M.power_setting].value] or power_usages["300kW"]
	end
	return multiplier
end

-- Quality lowers the whole power usage along a parabola:
-- factor = MIN + (1 - MIN) * (1 - i / N)^2, where i is the step above normal
-- and N the number of steps in the quality chain (normal -> next -> ... -> last).
-- Qualities outside the chain (defects, hidden) get no discount.
M.min_quality_factor = 0.2
local quality_factors
function M.quality_factor(quality_name)
	if not quality_factors then
		quality_factors = {}
		local chain, seen = {}, {}
		local quality = prototypes.quality["normal"]
		while quality and not seen[quality.name] do
			seen[quality.name] = true
			chain[#chain + 1] = quality
			quality = quality.next
		end
		local steps = #chain - 1
		local min_factor = M.min_quality_factor
		for i, tier in ipairs(chain) do
			-- A hidden link is still a step, but cannot confer a discount itself.
			if steps > 0 and not tier.hidden then
				quality_factors[tier.name] = min_factor + (1 - min_factor) * (1 - (i - 1) / steps) ^ 2
			end
		end
	end
	return quality_factors[quality_name] or 1
end

-- Quality factor of the unit, cached in unit_data (the quality of an entity never changes; the cache is
-- dropped on configuration changes, when the quality chain may change).
local function unit_quality_factor(unit_data)
	local factor = unit_data.power_factor
	if not factor then
		factor = M.quality_factor(unit_data.entity.quality.name)
		unit_data.power_factor = factor
	end
	return factor
end
M.unit_quality_factor = unit_quality_factor

local base_usage = 1000000 / 60
local function power_for_stacks(unit_data, stacks, tiers)
	local base = ((stacks ^ 0.35) * power_multiplier() + base_usage) * unit_quality_factor(unit_data)
	if not tiers or tiers <= 1 then return base, 0 end
	local extra = tiers - 1
	local surcharge = base * (5 * extra + extra * tiers / 2) / 100
	return base + surcharge, surcharge
end

-- Archive references are priced for one volume, not the whole active mix.
function M.nominal_power_usage(unit_data, count, tiers)
	local power = power_for_stacks(unit_data, ceil(count / (unit_data.stack_size or 1000)), tiers)
	return power
end

function M.update_power_usage(unit_data, count)
	local job, archive = unit_data.archive_job, unit_data.archive
	if job and job.reopen and job.reopen.rollback then job = nil end
	local tiers = unit_data.active_qualities or 0
	if job and job.quality and job.operation == "pack" then
		count = count - job.amount
		if unit_data.multi.stock[job.quality] == job.amount then tiers = tiers - 1 end
	end
	local stacks = ceil(count / (unit_data.stack_size or 1000))
	-- Older saves have a total but no cached breakdown. Reprice on the first visit.
	if unit_data.power ~= nil and unit_data.power_stacks == stacks and unit_data.power_tiers == tiers
		and (not unit_data.multi or unit_data.power_surcharge ~= nil) then return end
	local powersource = unit_data.powersource
	if not (powersource and powersource.valid) then return end
	local power_usage, surcharge
	if unit_data.multi then
		local cold = archive and archive.reference or 0
		if job and job.operation == "unpack" then cold = math.max(0, cold - job.reference) end
		if job and job.operation == "pack" and count == 0 then
			power_usage, surcharge = 0, 0
		else
			power_usage, surcharge = power_for_stacks(unit_data, stacks, tiers)
		end
		power_usage = power_usage + cold * 0.1
	elseif job and job.operation == "pack" then
		-- Only the frozen active party moves to the work interface.
		power_usage = archive and archive.reference * 0.1 or 0
	else
		power_usage = power_for_stacks(unit_data, stacks)
		if archive and not job then power_usage = power_usage + archive.reference * 0.1 end
	end
	unit_data.power_stacks, unit_data.power_tiers, unit_data.power_surcharge = stacks, tiers, surcharge
	if power_usage == unit_data.power then return end
	powersource.power_usage = power_usage
	-- The dedicated work interface pays for packaging. Do not carry the old
	-- operating charge into it or make a zero-size GUI buffer.
	powersource.electric_buffer_size = math.max(1, power_usage)
	if power_usage == 0 then powersource.energy = 0 end
	unit_data.power = power_usage
end

function M.clear_warning(unit)
	local sprite = unit.weak_warning
	if sprite and sprite.valid then sprite.destroy() end
	unit.weak_warning = nil
end

-- Automatic visits are 60 ticks apart; forced updates never enter has_power.
-- Hide each pulse on its own phase, not the globally synchronized blink clock.
function M.hide_due_warnings(tick)
	local hides = storage.pds_warning_hides
	local list = hides and hides[tick]
	if not list then return end
	for _, sprite in ipairs(list) do if sprite.valid then sprite.visible = false end end
	hides[tick] = nil
	if not next(hides) then storage.pds_warning_hides = nil end
end

local function show_warning(unit, entity)
	local sprite = unit.weak_warning
	if sprite and sprite.valid and sprite.surface == entity.surface then
		sprite.visible = true
	else
		M.clear_warning(unit)
		sprite = rendering.draw_sprite {sprite="utility.electricity_icon", x_scale=0.5, y_scale=0.5,
			target=entity, surface=entity.surface}
		unit.weak_warning = sprite
	end
	local hides = storage.pds_warning_hides
	if not hides then hides = {}; storage.pds_warning_hides = hides end
	local due = game.tick + 30
	local list = hides[due]
	if not list then list = {}; hides[due] = list end
	list[#list+1] = sprite
end

function M.has_charge(energy, demand)
	return energy >= demand * 0.9
end

function M.has_power(unit_data)
	local powersource = unit_data.powersource
	local energy = powersource.energy
	local buffer = unit_data.power or powersource.electric_buffer_size
	local entity = unit_data.entity
	if not M.has_charge(energy, buffer) then
		if energy ~= 0 and M.indicators_enabled() then show_warning(unit_data, entity)
		elseif unit_data.weak_warning then M.clear_warning(unit_data) end
		return false
	end
	if unit_data.weak_warning then M.clear_warning(unit_data) end
	return not entity.to_be_deconstructed()
end

-- Items whose stacks carry data (equipment grids, inventories, tags, blueprints, vehicles)
-- would lose it in the counter. Spoilable items would stop spoiling.
local data_item_types = {
	["armor"] = true,
	["item-with-entity-data"] = true,
	["item-with-tags"] = true,
	["item-with-label"] = true,
	["item-with-inventory"] = true,
	["blueprint"] = true,
	["blueprint-book"] = true,
	["deconstruction-item"] = true,
	["upgrade-item"] = true,
	["copy-paste-tool"] = true,
	["selection-tool"] = true,
	["spidertron-remote"] = true,
	["space-platform-starter-pack"] = true,
}
local vehicle_types = {
	["car"] = true,
	["spider-vehicle"] = true,
	["locomotive"] = true,
	["cargo-wagon"] = true,
	["fluid-wagon"] = true,
	["artillery-wagon"] = true,
	["infinity-cargo-wagon"] = true,
}

-- Cache only prototype facts for this Lua state. Replacing a physical stack
-- never changes the prototype, but can change every instance-level check.
local traits = {}
local function classify(name)
	local proto = prototypes.item[name]
	local kind = proto and proto.type
	local info = {reason="ok"}
	if not proto then info.reason = "missing"
	elseif proto.get_spoil_ticks() ~= 0 then info.reason = "spoil"
	elseif data_item_types[kind] or proto.equipment_grid then info.reason = "data"
	else
		local place = proto.place_result
		if place and vehicle_types[place.type] then info.reason = "data"
		elseif kind == "ammo" then info.magazine = proto.magazine_size
		elseif kind == "tool" or kind == "repair-tool" then info.limits = {} end
	end
	traits[name] = info
	return info
end

function M.storable_reason(name)
	return (traits[name] or classify(name)).reason
end

function M.is_storable(name)
	return M.storable_reason(name) == "ok"
end

local function full_stack(stack, info, quality)
	if stack.item or stack.health < 1 then return false end
	if info.magazine then return stack.ammo >= info.magazine end
	local limits = info.limits
	if not limits then return true end
	quality = quality or stack.quality.name
	local durability = limits[quality]
	if durability == nil then
		durability = stack.prototype.get_durability(quality) or false
		limits[quality] = durability
	end
	return not durability or stack.durability >= durability
end

function M.storable_stack(stack)
	local name = stack.name
	local info = traits[name] or classify(name)
	return info.reason == "ok" and full_stack(stack, info)
end

-- Only a single synchronous GUI traversal may share this observation. Transfers,
-- locking and starting archive work call without a sample and read live slots.
function M.unsafe_item(inventory, sample)
	if sample and sample.refused ~= nil then return sample.refused or nil end
	-- Count empty filtered AND barred slots. Stop after the last occupied
	-- slot, not the first gap: mixed qualities and worn tails still matter.
	local size, refused = #inventory, nil
	local remaining = size - inventory.count_empty_stacks(true, true)
	if remaining > 0 then
		for i = 1, size do
			local stack = inventory[i]
			if stack.valid_for_read then
				if not M.storable_stack(stack) then refused = stack.name; break end
				remaining = remaining - 1
				if remaining == 0 then break end
			end
		end
	end
	if sample then sample.refused = refused or false end
	return refused
end

-- Take only real, fully representable stacks. An optional receiver credits
-- only its accepted amount before reducing the exact same physical source slot.
function M.move_storable(inventory, name, quality, count, receiver)
	if count <= 0 then return 0 end
	local info = traits[name] or classify(name)
	if info.reason ~= "ok" then return 0 end
	local moved = 0
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.name == name and stack.quality.name == quality and full_stack(stack, info, quality) then
			local available = stack.count
			local requested = min(count - moved, available)
			local amount = receiver and receiver.insert{name=name, quality=quality, count=requested} or requested
			if amount == 0 then break end
			if available == amount then stack.clear() else stack.count = available - amount end
			moved = moved + amount
			-- All later candidates have the same item, quality and instance state.
			if moved == count or amount < requested then break end
		end
	end
	return moved
end

-- Status text for an item the unit refuses.
function M.refusal_text(name)
	local reason = M.storable_reason(name)
	local localised_name = prototypes.item[name] and prototypes.item[name].localised_name or name
	if reason == "spoil" then return {"entity-status.cannot-store", localised_name} end
	return {"entity-status.cannot-store-data", localised_name}
end

-- Keep the complete native stacks if the world cannot accept a spill. The
-- exceptional escrow is not part of the active/cold counter and is never replayed.
function M.spill_stack(entity, stack)
	local surface = entity.surface
	if surface.platform then return false end
	local count = stack.count
	local drops = surface.spill_item_stack{position=entity.position, stack=stack, enable_looted=true,
		force=entity.force_index, allow_belts=false, use_start_position_on_failure=true, drop_full_stack=true}
	local delivered = 0
	for _, drop in ipairs(drops) do
		if drop.valid and drop.stack.valid_for_read then delivered = delivered + drop.stack.count end
	end
	if delivered >= count then stack.clear(); return true end
	if delivered > 0 then stack.count = count - delivered end
	return false
end

function M.preserve_overflow(entity, overflow)
	if overflow.is_empty() then overflow.destroy(); return end
	local records = storage.pds_overflow_conflicts or {}
	storage.pds_overflow_conflicts = records
	local number = entity.unit_number
	local list = records[number] or {}
	records[number] = list
	list[#list+1] = {surface=entity.surface.name, position=entity.position, inventory=overflow}
	log("Memory storage "..number..": undelivered stacks retained in storage.pds_overflow_conflicts")
	game.print{"mod-gui.memory-buffer-conflict", number}
end

-- Mining is not cancellable here. If another handler took the shell, don't mint a
-- second one. Keep the payload in the save for manual reconciliation, never auto-replay it.
local function preserve_conflict(entity, packed, reason)
	local records = storage.packing_conflicts or {}
	records[entity.unit_number] = {surface = entity.surface.name, position = entity.position, packed = packed, reason = reason}
	storage.packing_conflicts = records
	log("Memory storage " .. entity.unit_number .. ": " .. reason .. "; retained in storage.packing_conflicts")
	game.print({"mod-gui.memory-packing-conflict", entity.unit_number})
end

-- A unit can itself hold units of its own type. After banking, count the
-- remaining interchangeable shells before an actual mine, never on a mark.
local function shell_stacks(inventory, name, quality, health)
	local count, first = 0, nil
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.name == name and stack.quality.name == quality
			and math.abs(stack.health - health) < 1e-6 and not stack.item then
			first = first or stack
			count = count + stack.count
		end
	end
	return count, first
end

function M.shell_witness(unit, tick)
	unit.shell_witness = nil
	local entity, inv = unit.entity, unit.inventory
	if not unit.item or unit.count == 0 or not (inv and inv.valid) or inv.is_empty() then return end
	local name, quality = entity.name, entity.quality.name
	if inv.get_item_count{name=name, quality=quality} == 0 then return end
	local count = shell_stacks(inv, name, quality, entity.health / entity.max_health)
	if count > 0 then unit.shell_witness = {tick=tick, count=count} end
end

function M.pack_mined(entity, buffer, packed, witness)
	local count, shell = shell_stacks(buffer, entity.name, packed.quality, packed.health)
	if shell and witness and witness.tick == game.tick then
		-- A previous handler may have taken the shell. Only a surplus over
		-- same-tick cargo is replaceable; do not guess from stack order.
		local inv = entity.get_inventory(defines.inventory.chest)
		local remaining = inv and inv.valid and shell_stacks(inv, entity.name, packed.quality, packed.health) or 0
		if count + remaining <= witness.count then shell = nil end
	end
	if not shell then return preserve_conflict(entity, packed, "missing or ambiguous mined shell") end
	-- Replacing a singleton needs no spare slot and leaves unrelated mining products alone.
	if shell.count == 1 and shell.can_set_stack(packed) and shell.set_stack(packed) then return end
	-- Reserve exactly one shell before delivery. A name-only remove could pick a different stack or fail
	-- after the packed item was already issued. A refused delivery returns the original native instance.
	local reserved = game.create_inventory(1)
	if not reserved[1].transfer_stack(shell, 1) then
		M.preserve_overflow(entity, reserved)
		return preserve_conflict(entity, packed, "cannot reserve mined shell")
	end
	local delivered = buffer.insert(packed) == 1
	if not delivered and not entity.surface.platform then
		delivered = #entity.surface.spill_item_stack{
			position = entity.position, stack = packed, enable_looted = true,
			allow_belts = false, use_start_position_on_failure = true,
		} > 0
	end
	if delivered then reserved.destroy(); return end
	buffer.transfer_from_stack(reserved[1])
	M.preserve_overflow(entity, reserved)
	return preserve_conflict(entity, packed, "delivery refused")
end

-- ConfigurationChangedData already maps each old name to its final name in
-- that configuration. Apply each epoch once: IDs can be swapped or reused.
local history_key = {fluid="fluid_rename_history", item="pds_item_rename_history", quality="pds_quality_rename_history"}
function M.revision(kind)
	local history = storage[history_key[kind]]
	return history and #history or 0
end

-- A legacy lock without a count is empty. A supplied but unreadable
-- balance must stay distinguishable from an empty lock for both kinds.
function M.packed_amount(value)
	if value == nil then return 0 end
	local count = tonumber(value)
	if not count or count ~= count or count < 0 or count == math.huge then return nil end
	return count
end

-- Old tags may contain decimal text. Test integrality *before* rounding to
-- a Lua double: near 2^53 even a nonzero tenths digit can otherwise vanish.
function M.packed_item_count(value)
	if type(value) ~= "string" then
		local n = M.packed_amount(value)
		if n and n <= M.max_item_count and n % 1 == 0 then return n end
		return nil
	end
	local mantissa, power = value:match("^%s*%+?([%d%.]+)[eE]([+-]?%d+)%s*$")
	if not mantissa then mantissa, power = value:match("^%s*%+?([%d%.]+)%s*$"), "0" end
	if not mantissa then return nil end
	local whole, fraction = mantissa:match("^(%d*)%.(%d*)$")
	if not whole then whole, fraction = mantissa:match("^(%d+)$"), "" end
	if not whole or (whole == "" and fraction == "") then return nil end
	return amount.integer(whole, fraction, tonumber(power))
end

function M.restore_packed(kind, unit, tags)
	if not tags then return end
	if type(tags.name) ~= "string" or tags.name == "" then
		if tags.count ~= nil or tags.pds_quality_stock ~= nil then
			M.retain_stock(unit.entity, tags, "packed balance without a material")
		end
		return
	end
	kind.restore_from_tags(unit, tags)
end

-- Rename tables collected from configuration changes: old name -> new name, false if removed.
function M.record_migrations(changes)
	local migrations = changes and changes.migrations
	if not migrations then return end
	for kind, key in pairs(history_key) do
		local renames = migrations[kind]
		if renames and next(renames) then
			storage.renames[kind] = storage.renames[kind] or {}
			local epoch = {}
			for old, new in pairs(renames) do
				local successor = (new ~= "" and new) or false
				storage.renames[kind][old] = successor
				epoch[old] = successor
			end
			storage[key] = storage[key] or {}
			table.insert(storage[key], epoch)
		end
	end
end

-- Current name of a stored prototype, following recorded renames; nil if it is gone.
function M.resolve(kind, name, exists, revision)
	if type(name) ~= "string" then return nil end
	if type(revision) == "number" and revision >= 0 and revision % 1 == 0 then
		local n = M.revision(kind)
		if revision <= n then
			local history = storage[history_key[kind]]
			for i = revision + 1, n do
				local successor = history[i][name]
				if successor == false then return nil, "removed" end
				name = successor or name
			end
			return exists(name) and name or nil
		end
	end
	-- Legacy payloads do not identify their era. Keep a still-registered name.
	local renames = storage.renames and storage.renames[kind]
	local seen
	while type(name) == "string" do
		if exists(name) then return name end
		local next_name = renames and renames[name]
		if next_name == false then return nil, "removed" end
		if not next_name or (seen and seen[name]) then return nil end
		seen = seen or {}
		seen[name] = true
		name = next_name
	end
end

return M
