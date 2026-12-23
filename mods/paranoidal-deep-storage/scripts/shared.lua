-- Helpers shared by the item and the fluid memory units.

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
M.max_item_count = 2^53 - 1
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

-- Fluid amounts below this are treated as empty (float dust of remove/insert).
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
	if n >= 1e21 then return string.format("%.4g", n) end
	local digits = string.format("%.0f", n)
	local grouped = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (grouped:gsub("^ ", ""))
end

-- For liquids and rates: keep small fractions instead of showing a positive reading as zero.
function M.format_fractional(n)
	if n >= 1e15 or (n > 0 and n < 0.001) then return string.format("%.5g", n) end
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

local function wire_count(total) return min(2147483647, floor(total)) end

function M.update_combinator(combinator, signal, total, previous)
	local count = wire_count(total)
	local section = control_section(combinator)
	if previous and wire_count(previous) == count and section.is_manual then
		-- A script may have edited or replaced the slot since the last publication.
		-- Read only on a would-be duplicate, and skip only an exact match.
		local slot = section.get_slot(1)
		local value = slot and slot.value
		if type(value)=="table" and slot.min == count and slot.max == count and (value.type or "item") == signal.type
			and value.name == signal.name and value.quality == signal.quality
			and value.comparator == "=" and not slot.import_from and not slot.minimum_delivery_count
			and (not slot.request_from or slot.request_from == "planet") then return end
	end
	section.set_slot(1, {value = signal, min = count, max = count})
end

function M.clear_combinator(combinator)
	-- An absent section cannot be publishing a stale signal. Do not create one to clear it.
	local control = combinator.get_control_behavior()
	local section = control and control.get_section(1)
	if section and section.is_manual and section.get_slot(1).value then section.clear_slot(1) end
end

-- Script-built bodies can overlap, even across forces. Position finds candidates;
-- only the actual references in unit records establish ownership. This disposable
-- index is rebuilt on the first part operation after load. Healthy periodic visits do not use it.
local claims, part_ids
local clone_tick, clone_donors

function M.expire_clone_proofs(tick)
	if clone_tick and clone_tick ~= tick then clone_tick, clone_donors = nil, nil end
end

function M.note_body_clone(source, destination)
	local tick = game.tick
	M.expire_clone_proofs(tick)
	if not clone_donors then clone_tick, clone_donors = tick, {} end
	clone_donors[destination.unit_number] = source.unit_number
end

local function remember(unit, field, part)
	local ids = part_ids[field]
	local old, id = ids[unit], part and part.valid and part.unit_number or nil
	if old == id then return end
	if old then claims[old] = claims[old] > 1 and claims[old] - 1 or nil end
	if id then claims[id] = (claims[id] or 0) + 1 end
	ids[unit] = id
end
local function index_parts()
	if claims then return end
	claims, part_ids = {}, {powersource = {}, combinator = {}}
	for _, units in ipairs({storage.units, storage.fluid_units}) do
		for _, unit in pairs(units) do
			remember(unit, "powersource", unit.powersource)
			remember(unit, "combinator", unit.combinator)
		end
	end
end
local function replace_part(unit, field, part)
	index_parts()
	local old = unit[field]
	remember(unit, field, part)
	unit[field] = part
	if old and old ~= part and old.valid and not claims[old.unit_number] then old.destroy() end
end
function M.release_parts(unit)
	replace_part(unit, "powersource", nil)
	replace_part(unit, "combinator", nil)
end
-- Old overlapping records may already share a part. Keep the original and its
-- wires for one record; the other runs the ordinary repair path before use.
function M.separate_shared_parts(unit)
	index_parts()
	for field, ids in pairs(part_ids) do
		local id = ids[unit]
		if id and claims[id] > 1 then replace_part(unit, field, nil) end
	end
end
local function centered(part, x, y)
	local p = part.position
	return p.x == x and p.y == y
end
local function find_or_create(entity, name, position)
	index_parts()
	local surface, quality, force = entity.surface, entity.quality, entity.force_index
	local x, y = position.x or position[1], position.y or position[2]
	local part, foreign
	-- A bare find_entity name only includes normal quality in 2.1.
	for _, candidate in ipairs(surface.find_entities_filtered{name=name, position=position}) do
		if not claims[candidate.unit_number] and centered(candidate, x, y) then
			if candidate.force_index == force then
				if candidate.quality.name == quality.name then part = candidate; break end
				part = part or candidate
			else foreign = foreign or candidate end
		end
	end
	if not part then
		if foreign then foreign.destroy() end -- unclaimed legacy helper, not another owner's wire
		part = surface.create_entity {name = name, position = position, force = entity.force, quality = quality}
	end
	part.destructible = false
	return part
end

function M.attach_powersource(unit_data, name)
	local entity = unit_data.entity
	replace_part(unit_data, "powersource", find_or_create(entity, name, entity.position))
	unit_data.power = nil -- the buffer size of this power source is not known yet
end

function M.attach_combinator(unit_data, name, position)
	local combinator = find_or_create(unit_data.entity, name, position)
	combinator.operable = false
	replace_part(unit_data, "combinator", combinator)
	unit_data.previous_total = nil
end

-- A helper may arrive before its body. Let all same-tick clone handlers attach their parts first.
local function defer_part(part)
	local pending = storage.pds_pending_parts or {}
	storage.pds_pending_parts = pending
	pending[part.unit_number] = {entity=part, tick=game.tick}
end

function M.retire_unclaimed_parts(tick)
	local pending = storage.pds_pending_parts
	if not pending then return end
	index_parts()
	for number, entry in pairs(pending) do
		if entry.tick < tick then
			local part = entry.entity
			if part.valid and not claims[number] then part.destroy() end
			pending[number] = nil
		end
	end
	if not next(pending) then storage.pds_pending_parts = nil end
end

function M.adopt_cloned_part(kind, units, source, destination, position)
	index_parts()
	if claims[destination.unit_number] then return end
	local field = destination.name == kind.powersource_name and "powersource" or "combinator"
	local x, y = position.x or position[1], position.y or position[2]
	local donors = field == "combinator" and clone_tick == game.tick and clone_donors
	local count, missing, receiver, needs_part, matched = 0, 0, nil, nil, nil
	for _, body in ipairs(destination.surface.find_entities_filtered{name=kind.names, position=position, force=destination.force}) do
		if centered(body, x, y) then
			local id = body.unit_number
			receiver = units[id]
			if not receiver then return defer_part(destination) end -- body not registered yet
			count = count + 1
			local donor = donors and units[donors[id]]
			if donor and donor[field] == source then
				if matched then return defer_part(destination) end -- ambiguous ownership
				matched = receiver
			end
			if not (receiver[field] and receiver[field].valid) then missing, needs_part = missing + 1, receiver end
		end
	end
	if count == 0 then return defer_part(destination) end -- helper cloned first
	if matched then
		receiver = matched
		donors[receiver.entity.unit_number] = nil
	elseif missing == 1 then receiver = needs_part
	elseif missing > 1 then return defer_part(destination)
	else destination.destroy(); return end -- a helper alone may never replace a healthy owner's wires
	destination.destructible = false
	replace_part(receiver, field, destination)
	if field == "powersource" then
		receiver.power = nil
		M.update_power_usage(receiver, kind.total(receiver))
	else
		destination.operable = false -- keep the new combinator with the cloned area's wires
		receiver.previous_total = nil
		kind.refresh(receiver, receiver.entity.unit_number)
	end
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

-- Fluids count with a "stack size" of 1000. The power source is written only when the usage changes,
-- i.e. when the number of stored stacks changes; unit_data.power keeps the value written.
local base_usage = 1000000 / 60
local function power_for_stacks(unit_data, stacks)
	return ((stacks ^ 0.35) * power_multiplier() + base_usage) * unit_quality_factor(unit_data)
end

function M.nominal_power_usage(unit_data, count)
	return power_for_stacks(unit_data, ceil(count / (unit_data.stack_size or 1000)))
end

function M.update_power_usage(unit_data, count)
	local stacks = ceil(count / (unit_data.stack_size or 1000))
	if unit_data.power ~= nil and unit_data.power_stacks == stacks then return end
	local power_usage = power_for_stacks(unit_data, stacks)
	local job, archive = unit_data.archive_job, unit_data.archive
	if job and job.operation == "pack" then
		-- Only the frozen active party moves to the work interface.
		power_usage = archive and archive.reference * 0.1 or 0
	elseif archive and not job then power_usage = power_usage + archive.reference * 0.1 end
	unit_data.power_stacks = stacks
	if power_usage == unit_data.power then return end
	local powersource = unit_data.powersource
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

local function classify(name)
	local prototype = prototypes.item[name]
	if not prototype then return "missing" end
	if prototype.get_spoil_ticks() ~= 0 then return "spoil" end
	if data_item_types[prototype.type] or prototype.equipment_grid then return "data" end
	local place_result = prototype.place_result
	if place_result and vehicle_types[place_result.type] then return "data" end
	return "ok"
end

local storable_cache = {}
-- "ok", "spoil", "data" or "missing".
function M.storable_reason(name)
	local reason = storable_cache[name]
	if not reason then
		reason = classify(name)
		storable_cache[name] = reason
	end
	return reason
end

function M.is_storable(name)
	return M.storable_reason(name) == "ok"
end

-- A storable prototype can still have a non-fungible instance. Inspect the stack
-- before any transfer into the numeric counter (not just the prototype name).
function M.storable_stack(stack)
	if not M.is_storable(stack.name) or stack.item or stack.health < 1 then return false end
	if stack.is_ammo then return stack.ammo >= stack.prototype.magazine_size end
	if stack.is_tool or stack.is_repair_tool then
		local durability = stack.prototype.get_durability(stack.quality)
		if durability and stack.durability < durability then return false end
	end
	return true
end

-- Only a single synchronous GUI traversal may share this observation. Transfers,
-- locking and starting archive work call without a sample and read live slots.
function M.unsafe_item(inventory, sample)
	if sample and sample.refused ~= nil then return sample.refused or nil end
	local refused
	if not inventory.is_empty() then
		for i = 1, #inventory do
			local stack = inventory[i]
			if stack.valid_for_read and not M.storable_stack(stack) then
				refused = stack.name
				break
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
	local moved = 0
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.name == name and stack.quality.name == quality and M.storable_stack(stack) then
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

local function mined_shell(entity, buffer, packed)
	-- A single remaining namesake can be cargo if another handler already
	-- took the mined shell. Do not overwrite an item of different health.
	for i = 1, #buffer do
		local stack = buffer[i]
		if stack.valid_for_read and stack.name == entity.name and stack.quality.name == packed.quality
			and math.abs(stack.health - packed.health) < 1e-6 then return stack end
	end
end

function M.pack_mined(entity, buffer, packed)
	local shell = mined_shell(entity, buffer, packed)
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

function M.restore_packed(kind, unit, tags)
	if not tags then return end
	if type(tags.name) ~= "string" or tags.name == "" then
		if tags.count ~= nil then M.retain_stock(unit.entity, tags, "packed balance without a material") end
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
				if successor == false then return nil end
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
		if not next_name or (seen and seen[name]) then return nil end
		seen = seen or {}
		seen[name] = true
		name = next_name
	end
end

return M
