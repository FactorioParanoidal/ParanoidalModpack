-- State and behaviour of one item memory unit: storage.units[unit_number] = unit_data.
--
-- unit_data fields:
--   entity, powersource, combinator, inventory  - the chest and its hidden parts
--   item, quality       - locked item and its original quality (nil while unbound)
--   multi               - optional quality bank and output policy, see quality-stock.lua
--   count               - items in the counter, outside the chest
--   stack_size, comfortable - stack size of the item and the amount kept in the chest
--   output_only         - the locked item can no longer be stored (old saves): only given out
--   previous_total      - last total applied to the combinator and power use
--   display_total       - last total formatted for the Alt-mode label
--   storage_unit        - logistic storage variant (cached on first use; the entity name never changes)
--   power, power_stacks, power_factor - power usage, number of stacks and quality factor (caches)
--   text, icon, icon_quality - render object ids; shown_suffix/number cache the rounded label
--   lag_id              - update slot

local shared = require "scripts.shared"
local reading = require "scripts.amount"
local variants = require "scripts.variants"
local registry = require "scripts.registry"
local parts = require "scripts.parts"
local telemetry = require "scripts.telemetry"
local archive = require "scripts.archive"
local tiers = require "scripts.quality-stock"

local M = {}

M.names = variants.names
M.powersource_name = "memory-unit-powersource"
M.combinator_name = "memory-unit-combinator"

local chest = defines.inventory.chest
M.inventory_id = chest
local combinator_shift_x = 2.25
local combinator_shift_y = 1.75

local function item_exists(name) return prototypes.item[name] ~= nil end
local function quality_exists(name) return prototypes.quality[name] ~= nil end

function M.combinator_position(position)
	return {position.x + combinator_shift_x, position.y + combinator_shift_y}
end

local function comfortable_slots(entity)
	local variant = variants.variants[entity.name]
	return variant and variant.comfortable_slots or shared.comfortable_slots
end

-- Only the storage variant has a storage filter. Cached in unit_data so the update does not read the
-- entity name of every unit.
local function is_storage_unit(unit_data)
	local flag = unit_data.storage_unit
	if flag == nil then
		local variant = variants.variants[unit_data.entity.name]
		flag = variant ~= nil and variant.logistic_mode == "storage"
		unit_data.storage_unit = flag
	end
	return flag
end

-- Storage filter as names (the API reads it back as prototypes); nil without a filter.
local function read_storage_filter(entity)
	local filter = entity.storage_filter
	if not filter then return nil end
	local name, quality = filter.name, filter.quality or "normal"
	if type(name) ~= "string" then name = name.name end
	if type(quality) ~= "string" then quality = quality.name end
	return name, quality
end

-- Storage memory units: robots bring only the locked item. Reapplied when a player changes it.
local function sync_storage_filter(unit_data)
	if not is_storage_unit(unit_data) then return end
	local entity = unit_data.entity
	local name, quality = read_storage_filter(entity)
	local item = unit_data.item
	-- The logistic storage filter is an exact pair, unlike slot filters.
	-- Leave it empty for all qualities; the slots still enforce the item.
	if item and not unit_data.multi then
		if name ~= item or quality ~= unit_data.quality then
			entity.storage_filter = {name = item, quality = unit_data.quality}
		end
	elseif name then
		entity.storage_filter = nil
	end
end

-- get_item_count takes a synchronous value argument. Reuse it without caching the actual count.
local count_filter = {}
function M.inventory_count(unit_data)
	if not unit_data.item or unit_data.archive_job or unit_data.buffer_repair then return 0 end
	if unit_data.multi then return tiers.physical(unit_data) end
	count_filter.name, count_filter.quality = unit_data.item, unit_data.quality
	return unit_data.inventory.get_item_count(count_filter)
end

-- Everything stored, chest included.
function M.total(unit_data)
	return unit_data.count + M.inventory_count(unit_data)
end

local function only_matches(contents, item, quality)
	for _, entry in ipairs(contents) do
		if entry.name ~= item or quality and entry.quality ~= quality then return false end
	end
	return true
end

-- First item in the chest that the unit refuses to store, if any.
function M.unsafe_item(unit_data, sample)
	return shared.unsafe_item(unit_data.inventory, sample)
end

function M.set_filter(unit_data, matches)
	local inventory = unit_data.inventory
	local entity = unit_data.entity
	local item, quality = unit_data.item, unit_data.quality
	if unit_data.multi then quality = nil end
	local filter = {name = item, quality = quality}
	-- A synchronous get_contents()/is_empty() witness is valid only for this lock.
	if matches == nil then
		matches = inventory.is_empty() or only_matches(inventory.get_contents(), item, quality)
	end
	local overflow
	for i = 1, #inventory do
		if not matches then
			local stack = inventory[i]
			if stack.valid_for_read and (stack.name ~= item or quality and stack.quality.name ~= quality) and not shared.spill_stack(entity, stack) then
				overflow = overflow or game.create_inventory(#inventory)
				overflow[i].transfer_stack(stack)
			end
		end
		inventory.set_filter(i, filter)
	end
	if overflow then shared.preserve_overflow(entity, overflow) end
end

function M.clear_filter(unit_data)
	local inventory = unit_data.inventory
	if not inventory.is_filtered() then return end
	for i = 1, #inventory do
		inventory.set_filter(i, nil)
	end
end

local sprite_path = script.active_mods["Paranoidal-PixelArt"] and require("__Paranoidal-PixelArt__/sprite")
	or function(kind, name) return kind .. "/" .. name end

-- Alt-mode icon of the stored item (and its quality) above the amount.
function M.update_icon(unit_data)
	shared.destroy_render(unit_data.icon)
	shared.destroy_render(unit_data.icon_quality)
	unit_data.icon, unit_data.icon_quality = nil, nil

	local item = unit_data.item
	if not item or not shared.indicators_enabled() then return end
	local entity = unit_data.entity
	unit_data.icon = rendering.draw_sprite {
		sprite = sprite_path("item", item),
		target = {entity = entity, offset = {0, -0.9}},
		surface = entity.surface,
		x_scale = 1.25,
		y_scale = 1.25,
		only_in_alt_mode = true
	}.id
	local quality = unit_data.quality
	if unit_data.multi or quality and quality ~= "normal" and prototypes.quality[quality] then
		unit_data.icon_quality = rendering.draw_sprite {
			sprite = unit_data.multi and "utility/any_quality" or sprite_path("quality", quality),
			target = {entity = entity, offset = {-0.55, -0.35}},
			surface = entity.surface,
			x_scale = 0.6,
			y_scale = 0.6,
			only_in_alt_mode = true
		}.id
	end
end

function M.lock(unit_data, item, quality, matches)
	local prototype = prototypes.item[item]
	quality = quality or "normal"
	if unit_data.item ~= item or unit_data.quality ~= quality then telemetry.clear(unit_data) end
	unit_data.item = item
	unit_data.quality = quality
	unit_data.stack_size = prototype.stack_size
	unit_data.comfortable = prototype.stack_size * comfortable_slots(unit_data.entity)
	unit_data.output_only = (not shared.is_storable(item)) or nil
	unit_data.previous_total = nil
	if not unit_data.archive_job and not unit_data.buffer_repair then M.set_filter(unit_data, matches) end
	M.update_icon(unit_data)
	sync_storage_filter(unit_data)
end

-- Activation is explicit, never a side effect of researching the technology.
function M.set_multi(unit, enabled)
	if unit.archive_job or enabled == (unit.multi ~= nil) then return end
	local q = unit.quality
	if enabled then
		if unit.output_only or not tiers.unlocked(unit.entity.force) then return end
		tiers.enable(unit)
	else
		local ok, only = tiers.single(unit, tiers.read(unit, true))
		if not ok or not shared.clear_qualities(unit) then return end
		q = only
		tiers.disable(unit, q)
	end
	unit.archive_epoch = (unit.archive_epoch or 0) + 1
	unit.power_stacks = nil
	if unit.item then M.lock(unit, unit.item, q) end
	M.update(unit, unit.entity.unit_number, true)
end

-- Back to an empty unit without a filter. The counter is dropped: callers make sure it is empty
-- or that its item no longer exists.
function M.reset(unit_data)
	if unit_data.archive_guard then return end
	unit_data.archive_epoch = (unit_data.archive_epoch or 0) + 1
	telemetry.clear(unit_data)
	unit_data.item = nil
	unit_data.quality = nil
	unit_data.stack_size = nil
	unit_data.comfortable = nil
	unit_data.output_only = nil
	unit_data.count = 0
	unit_data.previous_total = nil
	unit_data.multi, unit_data.active_qualities = nil, nil
	if unit_data.archive_auto then unit_data.archive_auto.holds = nil end
	shared.clear_qualities(unit_data)
	archive.observe_auto(unit_data, 0)
	if not unit_data.buffer_repair then M.clear_filter(unit_data) end
	M.update_icon(unit_data)
	sync_storage_filter(unit_data)
	shared.clear_display_text(unit_data)
	shared.clear_combinator(unit_data.combinator)
	shared.update_power_usage(unit_data, 0)
end

-- Locks an empty unit to the first item put into it. Waits while the chest holds anything
-- that cannot be stored: locking would spill it.
function M.detect_item(unit_data)
	if unit_data.inventory.is_empty() then
		-- An empty storage unit takes the item of a storage filter set by the player.
		if not is_storage_unit(unit_data) then return false end
		local name, quality = read_storage_filter(unit_data.entity)
		if not (name and shared.is_storable(name) and prototypes.quality[quality]) then return false end
		M.lock(unit_data, name, quality, true)
		return true
	end
	if M.unsafe_item(unit_data) then return false end
	local contents = unit_data.inventory.get_contents()
	local candidate = contents[1]
	if not candidate then return false end
	M.lock(unit_data, candidate.name, candidate.quality, #contents == 1 or
		(unit_data.multi ~= nil and only_matches(contents, candidate.name)))
	return true
end

-- Drops the record and the hidden parts. `lost`: the unit vanished without an event (logged).
function M.forget(unit_number, unit_data, lost)
	archive.forget(unit_number, unit_data)
	registry.set(storage.units, unit_number, nil)
	shared.clear_warning(unit_data)
	parts.release(unit_data)
	shared.destroy_render(unit_data.text)
	shared.destroy_render(unit_data.icon)
	shared.destroy_render(unit_data.icon_quality)
	if lost and unit_data.archive then
		log(string.format("memory unit %s disappeared: lost cold archive of %s x %s (%s)", unit_number,
			unit_data.archive.count, unit_data.archive.item, unit_data.archive.quality or "all qualities"))
	end
	if lost and unit_data.item and (unit_data.count or 0) > 0 then
		log(string.format("memory unit %s disappeared without an event: lost %s x %s (%s)",
			unit_number, unit_data.count, unit_data.item, unit_data.quality or "normal"))
	end
end

-- False if the unit is gone. Lost hidden parts are recreated instead of deleting the unit.
function M.ensure_valid(unit_data, unit_number)
	-- A failed detached resize can leave no inventory handle at all. Repair
	-- before the ordinary validity check, even if the body is now empty.
	if unit_data.buffer_repair and unit_data.entity.valid and not archive.retry_buffer(unit_data) then return false end
	return parts.ensure(M, unit_data, unit_number)
end

local function update_display(unit_data, total)
	if total == unit_data.display_total and unit_data.text then return end
	shared.update_display_text(unit_data, total)
	unit_data.display_total = total
end

function M.refresh_indicators(unit_data)
	shared.clear_warning(unit_data)
	M.update_icon(unit_data)
	shared.clear_display_text(unit_data)
	if unit_data.item and shared.indicators_enabled() then update_display(unit_data, M.total(unit_data)) end
end

function M.update_exterior(unit_data, total, force)
	shared.publish_signal(unit_data, "item", unit_data.item, unit_data.quality, total, force)
	shared.update_power_usage(unit_data, total)
end

local function publish(unit_data, total, force, service)
	if shared.indicators_enabled() then
		if service then
			if not shared.get_render(unit_data.text) then unit_data.text = nil end
			if not shared.get_render(unit_data.icon) or ((unit_data.multi or unit_data.quality ~= "normal") and not shared.get_render(unit_data.icon_quality)) then
				M.update_icon(unit_data)
			end
		end
		update_display(unit_data, total)
	end
	if not unit_data.multi and (force or service or total ~= unit_data.previous_total) then M.update_exterior(unit_data, total, force) end
end

-- Never debit a native slot for an amount the active and cold counters cannot represent together.
local function bank(unit, inventory, requested)
	if unit.multi then return tiers.bank(unit, inventory, requested) end
	local limit = math.min(requested, shared.item_room(unit))
	if limit <= 0 then return 0 end
	local moved = shared.move_storable(inventory, unit.item, unit.quality, limit)
	unit.count = unit.count + moved
	return moved
end

-- Return the physical count after the actual transfer. Always preserve the
-- observed order of slots; sort only after something really moved.
local function exchange(unit, physical)
	local excess = physical - unit.comfortable
	local inventory = unit.inventory
	if excess > 0 and not unit.output_only then
		local moved = bank(unit, inventory, excess)
		if moved > 0 then inventory.sort_and_merge() end
		return physical - moved
	elseif excess < 0 and unit.count > 0 then
		local count = math.min(-excess, unit.count, 4294967295)
		local moved = inventory.insert{name=unit.item, quality=unit.quality, count=count}
		if moved > 0 then
			unit.count = unit.count - moved
			inventory.sort_and_merge()
		end
		return physical + moved
	end
	return physical
end

-- Recovery and low power can observe a threshold dip but must never start
-- work. A forced observation also leaves the minute sampling clock alone.
local function observe(unit, physical, powered, force, service, snapshot)
	local total, low = reading.items(unit.count, physical)
	if snapshot then unit.active_qualities = #snapshot.rows end
	telemetry.observe(unit, game.tick, total, nil, not force, low)
	if unit.archive_auto then
		if force or not powered then archive.observe_auto(unit, total, snapshot)
		elseif archive.try_auto(unit, total, physical, snapshot) then return end
	end
	if snapshot then
		shared.publish_qualities(unit, snapshot.rows, total, force or service)
		shared.update_power_usage(unit, total)
	end
	publish(unit, total, force, service)
end

function M.recovered(unit)
	local snapshot = unit.multi and tiers.read(unit)
	local physical = snapshot and snapshot.physical or M.inventory_count(unit)
	if unit.output_only and not unit.archive and unit.count == 0 and physical == 0 then M.reset(unit); return end
	observe(unit, physical, false, true, nil, snapshot)
end

function M.update(unit, unit_number, force, service)
	if not M.ensure_valid(unit, unit_number) then return end
	-- Synchronise a locked storage filter even while the exchange is frozen.
	if unit.item then sync_storage_filter(unit) end
	if unit.archive_job then
		shared.publish_signal(unit, "virtual", archive.busy_signal, "normal", 1, force)
		shared.update_power_usage(unit, unit.count)
		return
	end
	local powered = force or shared.has_power(unit)
	if unit.multi then
		-- A packed unit from a more advanced force can still be emptied.
		local available = tiers.unlocked(unit.entity.force)
		if not unit.item and not available then unit.multi = nil end
		if unit.item then unit.output_only = (not available or not shared.is_storable(unit.item)) or nil end
	end
	if not unit.item and (not powered or not M.detect_item(unit)) then
		if unit.archive_auto then archive.observe_auto(unit, 0) end
		return
	end

	local snapshot = unit.multi and tiers.read(unit)
	local physical = snapshot and snapshot.physical or M.inventory_count(unit)
	if powered then
		if snapshot then
			tiers.exchange(unit, snapshot)
			physical = snapshot.physical
		else physical = exchange(unit, physical) end
		if unit.output_only and not unit.archive and unit.count == 0 and physical == 0 then M.reset(unit); return end
	end
	observe(unit, physical, powered, force, service, snapshot)
end

local function resize_chest(unit_data, overflow)
	local entity = unit_data.entity
	local ok, err = pcall(function() entity.set_inventory_size_override(chest, shared.buffer_slots, overflow) end)
	if not ok then log("memory unit: chest size override failed: " .. tostring(err)) end
	unit_data.inventory = entity.get_inventory(chest)
end

-- Keeps the chest at 300 slots whatever the unit quality. Items that do not fit go to the
-- counter (the locked item) or are spilled (anything else); nothing is deleted.
function M.fix_buffer_size(unit_data)
	if unit_data.archive_job or unit_data.buffer_repair then return end
	local entity = unit_data.entity
	local inventory = unit_data.inventory
	local size = #inventory
	if size == shared.buffer_slots then return end
	if inventory.is_empty() then
		-- No stacks to sort, move or protect.
		resize_chest(unit_data)
		return
	end

	local to_counter = unit_data.item and not unit_data.output_only
	if to_counter and not unit_data.multi then
		local excess = M.inventory_count(unit_data) - unit_data.comfortable
		if excess > 0 then
			bank(unit_data, inventory, excess)
		end
	end
	inventory.sort_and_merge()
	if size < shared.buffer_slots then
		-- Preserve the original bank and sort order but skip a temporary
		-- inventory: expanding a chest cannot evict stacks.
		resize_chest(unit_data)
		return
	end

	local overflow = game.create_inventory(size)
	resize_chest(unit_data, overflow)

	if to_counter then bank(unit_data, overflow, shared.item_room(unit_data)) end
	for i = 1, #overflow do
		local stack = overflow[i]
		if stack.valid_for_read then shared.spill_stack(entity, stack) end
	end
	shared.preserve_overflow(entity, overflow)
end

-- Contents of a packed unit (or of a unit taken over from deep-storage-unit). Renamed items follow
-- recorded migrations.
function M.restore_from_tags(unit_data, tags)
	local count = shared.packed_item_count(tags.count)
	if not count or count > shared.item_room(unit_data) then
		return shared.retain_stock(unit_data.entity, tags, "invalid or inexact packed count")
	end
	local item, reason = shared.resolve("item", tags.name, item_exists, tags.pds_item_revision)
	if not item then
		if count > 0 and reason ~= "removed" then return shared.retain_stock(unit_data.entity, tags, "unresolved packed item") end
		game.print {"mod-gui.migrated-item", shared.compactify(count), tags.name}
		return
	end
	local quality = tags.quality and shared.resolve("quality", tags.quality, quality_exists, tags.pds_quality_revision)
	if tags.quality and not quality then
		game.print{"mod-gui.memory-removed-quality", unit_data.entity.unit_number, tostring(tags.quality)}
	end
	if tags.pds_quality_stock ~= nil and not tiers.restore(unit_data, tags, count) then
		return shared.retain_stock(unit_data.entity, tags, "invalid quality manifest")
	end
	M.lock(unit_data, item, quality or "normal")
	unit_data.count = unit_data.count + count
end

-- Brings the unit up to date: power, exterior, item detection.
function M.refresh(unit_data, unit_number)
	if unit_data.buffer_repair then return end
	if unit_data.item or M.detect_item(unit_data) then
		M.update(unit_data, unit_number, true)
	else
		-- An adopted/cloned combinator may still contain its donor's signal.
		shared.clear_combinator(unit_data.combinator)
		shared.update_power_usage(unit_data, 0)
	end
end

-- One record per body, even when an earlier clone handler opened its native GUI.
local function new_record(entity, source)
	return parts.register(M, storage.units, {entity=entity, inventory=entity.get_inventory(chest)}, source)
end

function M.register(entity, tags)
	local unit_data = new_record(entity)
	M.fix_buffer_size(unit_data)
	shared.restore_packed(M, unit_data, tags)
	M.refresh(unit_data, entity.unit_number)
	return unit_data
end

-- Revalidates a stored unit after a configuration change (mod update, prototype migrations).
function M.migrate(unit_number, unit_data, item_revision, quality_revision)
	if not parts.prepare_migration(M, unit_data, unit_number) then return end
	unit_data.storage_unit = nil
	unit_data.inventory = unit_data.entity.get_inventory(chest)
	-- Render objects were cleared by the caller.
	unit_data.text, unit_data.shown, unit_data.icon, unit_data.icon_quality = nil, nil, nil, nil

	if unit_data.item then
		local item = shared.resolve("item", unit_data.item, item_exists, item_revision)
		if item then
			local quality = unit_data.quality and shared.resolve("quality", unit_data.quality, quality_exists, quality_revision)
			if not quality then
				if unit_data.quality then game.print{"mod-gui.memory-removed-quality", unit_number, tostring(unit_data.quality)} end
				quality = "normal"
			end
			local old_item, old_quality = unit_data.item, unit_data.quality
			M.lock(unit_data, item, quality)
			archive.migrate_filters(unit_data, old_item, old_quality, quality_revision)
			if unit_data.multi then tiers.migrate(unit_data, item, quality_revision)
			elseif unit_data.archive then unit_data.archive.item, unit_data.archive.quality = item, quality end
		else
			local lost = unit_data.count + (unit_data.archive and unit_data.archive.count or 0)
			archive.discard_removed(unit_data)
			game.print {"mod-gui.migrated-item", shared.compactify(lost), unit_data.item}
			M.reset(unit_data)
		end
	end
	M.fix_buffer_size(unit_data)
	M.refresh(unit_data, unit_number)
end

-- Cloned unit or one of its hidden parts (clone_area clones all of them, in any order).
function M.on_cloned(source, destination)
	local name = source.name
	if variants.variants[name] then
		local source_data = storage.units[source.unit_number]
		local unit_data = storage.units[destination.unit_number] or new_record(destination, source_data)
		if source_data then
			parts.note_body_clone(source, destination)
			-- No archived or frozen party follows a clone. Ordinary active
			-- stock keeps its pre-archive clone behaviour.
			archive.clone_buffer(source_data, unit_data)
			local same = unit_data.count == 0 or (source_data.item == unit_data.item and
				(source_data.multi or unit_data.multi or source_data.quality == unit_data.quality))
			if same and source_data.multi then
				if not unit_data.multi then tiers.enable(unit_data) end
				unit_data.multi.mode, unit_data.multi.pin = source_data.multi.mode, source_data.multi.pin
				-- A cloned combinator may still be publishing the donor's full prefix.
				if source_data.quality_signals then
					unit_data.quality_signals = {}
					for i, signal in ipairs(source_data.quality_signals) do
						unit_data.quality_signals[i] = {quality=signal.quality, count=signal.count}
					end
				end
			end
			if not source_data.archive_job and source_data.count > 0 then
				-- Early observation may already have moved physical surplus here. Don't relabel it.
				if same and source_data.count <= shared.item_room(unit_data) then
					if source_data.multi then
						for q, n in pairs(source_data.multi.stock) do tiers.credit(unit_data, q, n) end
					elseif unit_data.multi then tiers.credit(unit_data, source_data.quality, source_data.count)
					else unit_data.count = unit_data.count + source_data.count end
				else
					local payload = {name=source_data.item, quality=source_data.quality, count=source_data.count}
					-- Recovery records must not track subsequent changes to the donor's bank.
					if source_data.multi then
						payload.pds_quality_stock = {}
						for q, n in pairs(source_data.multi.stock) do payload.pds_quality_stock[q] = n end
					end
					shared.retain_stock(destination, payload, "cloned stock conflicts with the destination balance")
				end
			end
			if same and source_data.item then M.lock(unit_data, source_data.item, source_data.quality) end
		end
		M.fix_buffer_size(unit_data)
		M.refresh(unit_data, destination.unit_number)
		return
	end

	local position = destination.position
	if name == M.combinator_name then
		position = {position.x - combinator_shift_x, position.y - combinator_shift_y}
	end
	parts.adopt_cloned_part(M, storage.units, source, destination, position)
end

-- Mined unit: the unit item in the buffer is replaced by a packed unit with the contents.
-- Only the unit item is replaced: anything else in the buffer (chest contents) stays.
function M.pack(unit_data, entity, buffer)
	local item = unit_data.item
	-- If an event supplies a mining buffer, use the ordinary packed item
	-- for both parties. Script-raised destruction has no mining buffer.
	local cold = unit_data.archive and unit_data.archive.count or 0
	if unit_data.count > shared.max_item_count - cold then
		return shared.retain_stock(entity, {name=item, quality=unit_data.quality, active=unit_data.count, cold=cold},
			"combined mined count is outside the exact range")
	end
	local count = unit_data.count + cold
	if not (buffer and item and count > 0) then return end

	local tags = {name=item, count=count, quality=unit_data.quality,
		pds_item_revision=shared.revision("item"), pds_quality_revision=shared.revision("quality")}
	if unit_data.multi then tiers.pack(unit_data, tags) end
	shared.pack_mined(entity, buffer, {
		name = variants.packed_name(entity.name),
		count = 1,
		quality = entity.quality.name,
		health = entity.health / entity.max_health,
		tags = tags,
		custom_description = unit_data.multi and {"pds-quality.packed", shared.compactify(count), item} or
			{"item-description.memory-unit-with-tags", shared.compactify(count), item, unit_data.quality or "normal"}
	}, unit_data.shell_witness)
end

-- Before mining or deconstruction the chest is emptied into the counter.
function M.pre_mined(unit_data)
	if unit_data.archive_job then return end
	local item = unit_data.item
	if not item or unit_data.output_only then return end

	local in_inventory = M.inventory_count(unit_data)
	if in_inventory > 0 then bank(unit_data, unit_data.inventory, in_inventory) end
end

archive.refresh = function(unit) M.refresh(unit, unit.entity.unit_number) end

return M
