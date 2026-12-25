-- State and behaviour of one item memory unit: storage.units[unit_number] = unit_data.
--
-- unit_data fields:
--   entity, powersource, combinator, inventory  - the chest and its hidden parts
--   item, quality       - locked item (nil while the unit is empty)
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
local variants = require "scripts.variants"
local registry = require "scripts.registry"
local telemetry = require "scripts.telemetry"
local archive = require "scripts.archive"

local M = {}

M.names = variants.names
M.powersource_name = "memory-unit-powersource"
M.combinator_name = "memory-unit-combinator"

local chest = defines.inventory.chest
local combinator_shift_x = 2.25
local combinator_shift_y = 1.75

local function item_exists(name) return prototypes.item[name] ~= nil end
local function quality_exists(name) return prototypes.quality[name] ~= nil end

function M.combinator_position(position)
	return {position.x + combinator_shift_x, position.y + combinator_shift_y}
end

local function attach_parts(unit_data)
	shared.attach_powersource(unit_data, M.powersource_name)
	shared.attach_combinator(unit_data, M.combinator_name, M.combinator_position(unit_data.entity.position))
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
	if item then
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
	if not unit_data.item or unit_data.archive_job then return 0 end
	count_filter.name, count_filter.quality = unit_data.item, unit_data.quality
	return unit_data.inventory.get_item_count(count_filter)
end

-- Everything stored, chest included.
function M.total(unit_data)
	return unit_data.count + M.inventory_count(unit_data)
end

local function only_matches(contents, item, quality)
	local first = contents[1]
	return not first or (not contents[2] and first.name == item and first.quality == quality)
end

-- First item in the chest that the unit refuses to store, if any.
function M.unsafe_item(unit_data, sample)
	return shared.unsafe_item(unit_data.inventory, sample)
end

function M.set_filter(unit_data, matches)
	local inventory = unit_data.inventory
	local entity = unit_data.entity
	local item, quality = unit_data.item, unit_data.quality
	local filter = {name = item, quality = quality}
	-- A synchronous get_contents()/is_empty() witness is valid only for this lock.
	if matches == nil then
		matches = inventory.is_empty() or only_matches(inventory.get_contents(), item, quality)
	end
	local overflow
	for i = 1, #inventory do
		if not matches then
			local stack = inventory[i]
			if stack.valid_for_read and (stack.name ~= item or stack.quality.name ~= quality) and not shared.spill_stack(entity, stack) then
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

-- Alt-mode icon of the stored item (and its quality) above the amount.
function M.update_icon(unit_data)
	shared.destroy_render(unit_data.icon)
	shared.destroy_render(unit_data.icon_quality)
	unit_data.icon, unit_data.icon_quality = nil, nil

	local item = unit_data.item
	if not item or not shared.indicators_enabled() then return end
	local entity = unit_data.entity
	unit_data.icon = rendering.draw_sprite {
		sprite = "item/" .. item,
		target = {entity = entity, offset = {0, -0.9}},
		surface = entity.surface,
		x_scale = 1.25,
		y_scale = 1.25,
		only_in_alt_mode = true
	}.id
	local quality = unit_data.quality
	if quality and quality ~= "normal" and prototypes.quality[quality] then
		unit_data.icon_quality = rendering.draw_sprite {
			sprite = "quality/" .. quality,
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
	if not unit_data.archive_job then M.set_filter(unit_data, matches) end
	M.update_icon(unit_data)
	sync_storage_filter(unit_data)
end

-- Back to an empty unit without a filter. The counter is dropped: callers make sure it is empty
-- or that its item no longer exists.
function M.reset(unit_data)
	if unit_data.archive_guard then return end
	telemetry.clear(unit_data)
	unit_data.item = nil
	unit_data.quality = nil
	unit_data.stack_size = nil
	unit_data.comfortable = nil
	unit_data.output_only = nil
	unit_data.count = 0
	unit_data.previous_total = nil
	archive.observe_auto(unit_data, 0)
	M.clear_filter(unit_data)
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
	M.lock(unit_data, candidate.name, candidate.quality, #contents == 1)
	return true
end

-- Drops the record and the hidden parts. `lost`: the unit vanished without an event (logged).
function M.forget(unit_number, unit_data, lost)
	archive.forget(unit_number, unit_data)
	registry.set(storage.units, unit_number, nil)
	shared.clear_warning(unit_data)
	shared.release_parts(unit_data)
	shared.destroy_render(unit_data.text)
	shared.destroy_render(unit_data.icon)
	shared.destroy_render(unit_data.icon_quality)
	if lost and unit_data.archive then
		log(string.format("memory unit %s disappeared: lost cold archive of %s x %s (%s)", unit_number,
			unit_data.archive.count, unit_data.archive.item, unit_data.archive.quality))
	end
	if lost and unit_data.item and (unit_data.count or 0) > 0 then
		log(string.format("memory unit %s disappeared without an event: lost %s x %s (%s)",
			unit_number, unit_data.count, unit_data.item, unit_data.quality or "normal"))
	end
end

-- False if the unit is gone. Lost hidden parts are recreated instead of deleting the unit.
function M.ensure_valid(unit_data, unit_number, migrating)
	local entity = unit_data.entity
	if not (entity and entity.valid) then
		M.forget(unit_number, unit_data, true)
		return false
	end
	if not (unit_data.inventory and unit_data.inventory.valid) then unit_data.inventory = entity.get_inventory(chest) end
	local repaired = false
	if not (unit_data.powersource and unit_data.powersource.valid) then
		shared.attach_powersource(unit_data, M.powersource_name)
		repaired = true
	end
	if not (unit_data.combinator and unit_data.combinator.valid) then
		shared.attach_combinator(unit_data, M.combinator_name, M.combinator_position(entity.position))
		if not unit_data.item then shared.clear_combinator(unit_data.combinator) end
		repaired = true
	end
	if repaired then
		unit_data.previous_total = nil
		-- Migration resolves old item/quality names and reacquires the native
		-- inventory before its mandatory final refresh. Do not query them here.
		if not migrating then shared.update_power_usage(unit_data, M.total(unit_data)) end
	end
	return true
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
	local previous = unit_data.previous_total
	unit_data.previous_total = total
	shared.update_combinator(unit_data.combinator, {type = "item", name = unit_data.item, quality = unit_data.quality},
		total, not force and previous or nil)
	shared.update_power_usage(unit_data, total)
end

local function publish(unit_data, total, force)
	if shared.indicators_enabled() then update_display(unit_data, total) end
	if force or total ~= unit_data.previous_total then M.update_exterior(unit_data, total, force) end
end

-- Never debit a native slot for an amount the active and cold counters cannot represent together.
local function bank(unit, inventory, requested)
	local limit = math.min(requested, shared.item_room(unit))
	if limit <= 0 then return 0 end
	local moved = shared.move_storable(inventory, unit.item, unit.quality, limit)
	unit.count = unit.count + moved
	return moved
end

function M.update(unit_data, unit_number, force)
	if not M.ensure_valid(unit_data, unit_number) then return end
	-- The native storage filter is independent of power and archive exchange.
	-- Leave an unlocked unit's player selection intact until detection can run.
	if unit_data.item then sync_storage_filter(unit_data) end
	if unit_data.archive_job then
		local previous = unit_data.previous_total
		shared.update_combinator(unit_data.combinator, {type="virtual", name=archive.busy_signal, quality="normal"}, 1,
			not force and previous == -1 and 1 or nil)
		unit_data.previous_total = -1 -- different from all published active counts
		shared.update_power_usage(unit_data, unit_data.count)
		return
	end
	if not force and not shared.has_power(unit_data) then
		-- Native exchange can change the physical buffer without powering deep stock
		-- moves. Keep the signal, demand and Alt display at the observed amount.
		if unit_data.item then
			local total = M.total(unit_data)
			archive.observe_auto(unit_data, total)
			telemetry.observe(unit_data, game.tick, total, nil, true)
			publish(unit_data, total)
		else archive.observe_auto(unit_data, 0) end
		return
	end
	if not unit_data.item and not M.detect_item(unit_data) then
		archive.observe_auto(unit_data, 0)
		return
	end

	local inventory = unit_data.inventory
	local item, quality = unit_data.item, unit_data.quality
	local comfortable = unit_data.comfortable
	local inventory_count = M.inventory_count(unit_data)
	local moved = false

	if inventory_count > comfortable then
		if not unit_data.output_only then
			local removed = bank(unit_data, inventory, inventory_count - comfortable)
			inventory_count = inventory_count - removed
			moved = removed > 0
		end
	elseif inventory_count < comfortable and unit_data.count > 0 then
		local to_add = math.min(comfortable - inventory_count, unit_data.count)
		local added = inventory.insert {name = item, count = to_add, quality = quality}
		unit_data.count = unit_data.count - added
		inventory_count = inventory_count + added
		moved = added > 0
	end

	-- An item that can no longer be stored is released once everything was taken out.
	if unit_data.output_only and not unit_data.archive and unit_data.count == 0 and inventory_count == 0 then
		M.reset(unit_data)
		return
	end

	if moved then inventory.sort_and_merge() end
	local total = unit_data.count + inventory_count
	telemetry.observe(unit_data, game.tick, total, nil, not force)
	if force then archive.observe_auto(unit_data, total)
	elseif archive.try_auto(unit_data, total) then return end
	publish(unit_data, total, force)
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
	if unit_data.archive_job then return end
	local entity = unit_data.entity
	local inventory = unit_data.inventory
	local size = #inventory
	if size == shared.buffer_slots then return end
	if inventory.is_empty() then
		-- No stacks can overflow. Nonempty legacy buffers still take the lossless path below.
		resize_chest(unit_data)
		return
	end

	local to_counter = unit_data.item and not unit_data.output_only
	if to_counter then
		local excess = M.inventory_count(unit_data) - unit_data.comfortable
		if excess > 0 then
			bank(unit_data, inventory, excess)
		end
	end
	inventory.sort_and_merge()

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
	local count = shared.packed_amount(tags.count)
	if not count or count > shared.item_room(unit_data) or count % 1 ~= 0 then
		return shared.retain_stock(unit_data.entity, tags, "invalid or inexact packed count")
	end
	local item = shared.resolve("item", tags.name, item_exists, tags.pds_item_revision)
	if not item then
		game.print {"mod-gui.migrated-item", shared.compactify(count), tags.name}
		return
	end
	local quality = tags.quality and shared.resolve("quality", tags.quality, quality_exists, tags.pds_quality_revision)
	if tags.quality and not quality then
		game.print{"mod-gui.memory-removed-quality", unit_data.entity.unit_number, tostring(tags.quality)}
	end
	M.lock(unit_data, item, quality or "normal")
	unit_data.count = unit_data.count + count
end

-- Brings the unit up to date: power, exterior, item detection.
function M.refresh(unit_data, unit_number)
	if unit_data.item or M.detect_item(unit_data) then
		M.update(unit_data, unit_number, true)
	else
		-- An adopted/cloned combinator may still contain its donor's signal.
		shared.clear_combinator(unit_data.combinator)
		shared.update_power_usage(unit_data, 0)
	end
end

-- One record per body, even when an earlier clone handler opened its native GUI.
local function new_record(entity)
	local unit_number = entity.unit_number
	local unit_data = {
		entity = entity,
		count = 0,
		inventory = entity.get_inventory(chest),
		lag_id = math.random(0, shared.update_slots - 1)
	}
	attach_parts(unit_data)
	registry.set(storage.units, unit_number, unit_data)
	script.register_on_object_destroyed(entity)
	return unit_data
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
	unit_data.count = unit_data.count or 0
	unit_data.storage_unit = nil
	-- Caches: the quality chain, the setting or the power source may have changed.
	unit_data.power, unit_data.power_factor = nil, nil
	shared.separate_shared_parts(unit_data)
	if not M.ensure_valid(unit_data, unit_number, true) then return end
	local entity = unit_data.entity
	script.register_on_object_destroyed(entity)
	unit_data.inventory = entity.get_inventory(chest)
	if not unit_data.lag_id or unit_data.lag_id >= shared.update_slots then
		unit_data.lag_id = math.random(0, shared.update_slots - 1)
	end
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
			archive.migrate_filters(unit_data, old_item, old_quality)
			if unit_data.archive then unit_data.archive.item, unit_data.archive.quality = item, quality end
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
		local unit_data = storage.units[destination.unit_number] or new_record(destination)
		if source_data then
			shared.note_body_clone(source, destination)
			-- No archived or frozen party follows a clone. Ordinary active
			-- stock keeps its pre-archive clone behaviour.
			archive.clone_buffer(source_data, unit_data)
			local same = unit_data.count == 0 or (source_data.item == unit_data.item and source_data.quality == unit_data.quality)
			if not source_data.archive_job and source_data.count > 0 then
				-- Early observation may already have moved physical surplus here. Don't relabel it.
				if same and source_data.count <= shared.item_room(unit_data) then
					unit_data.count = unit_data.count + source_data.count
				else
					shared.retain_stock(destination, {name=source_data.item, quality=source_data.quality, count=source_data.count},
						"cloned stock conflicts with the destination balance")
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
	shared.adopt_cloned_part(M, storage.units, source, destination, position)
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

	shared.pack_mined(entity, buffer, {
		name = variants.packed_name(entity.name),
		count = 1,
		quality = entity.quality.name,
		health = entity.health / entity.max_health,
		tags = {name = item, count = count, quality = unit_data.quality,
			pds_item_revision = shared.revision("item"), pds_quality_revision = shared.revision("quality")},
		custom_description = {
			"item-description.memory-unit-with-tags",
			shared.compactify(count),
			item,
			unit_data.quality or "normal"
		}
	})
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
