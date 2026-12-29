-- State and behaviour of one fluid memory unit: storage.fluid_units[unit_number] = unit_data.
--
-- unit_data fields:
--   entity, powersource, combinator - the tank and its hidden parts
--   item         - locked fluid (nil while the unit is empty)
--   temperature  - temperature of everything stored in the unit
--   count        - fluid in the counter, outside the tank (rounded high part)
--   residual     - signed low part, omitted when zero and in legacy records
--   comfortable  - amount kept in the tank
--   previous_total - last total shown on the combinator/text
--   power, power_stacks, power_factor - power usage, number of stacks and quality factor (caches)
--   text, animation - render object ids; shown_suffix/number cache the rounded label
--   lag_id       - update slot

local shared = require "scripts.shared"
local reading = require "scripts.amount"
local registry = require "scripts.registry"
local parts = require "scripts.parts"
local telemetry = require "scripts.telemetry"

local M = {}

M.name = "fluid-memory-unit"
M.names = {M.name}
M.packed_name = "fluid-memory-unit-with-tags"
M.powersource_name = "fluid-memory-unit-powersource"
M.combinator_name = "fluid-memory-unit-combinator"

local EPSILON = shared.epsilon
-- Temperature differences below this are float noise of the game's own mixing.
local TEMPERATURE_EPSILON = 0.01
local combinator_offset_y = -1.25

local function fluid_exists(name) return prototypes.fluid[name] ~= nil end

-- A small real transfer can be less than one step of a large Lua number.
-- Keep the rounding residue with its own balance, not in the native segment.
local function bank(unit, delta)
	if delta == 0 then return end
	unit.count, unit.residual = reading.volume(unit.count, delta, unit.residual)
end

function M.combinator_position(position)
	return {position.x, position.y + combinator_offset_y}
end

-- Half of the tank's own volume (the capacity alone may report a whole connected segment).
-- Factorio 2.1: LuaEntity::fluidbox was removed; the fluid box is read on the entity, its volume through get_volume().
function M.comfortable(entity)
	local volume = entity.get_fluid_box_prototype(1).get_volume()
	return 0.5 * math.min(volume, entity.get_fluid_capacity(1))
end

-- Amount and temperature of the locked fluid in the tank.
function M.buffer(unit_data, fluid)
	-- false is a witnessed empty tank. nil requires a fresh native read.
	if fluid == nil then fluid = unit_data.entity.get_fluid(1) end
	if fluid and fluid.name == unit_data.item then return fluid.amount, fluid.temperature end
	return 0, nil
end

-- Everything stored, tank included.
function M.total(unit_data)
	local physical = M.buffer(unit_data)
	local total = reading.volume(unit_data.count, physical, unit_data.residual)
	return total
end

-- The physical reading belongs to the native segment. An isolated unit can
-- enforce its colder temperature; connected tanks cannot have private temperatures.
function M.observed_temperature(unit_data, amount, physical_temperature)
	if amount <= EPSILON then return nil end
	return physical_temperature or unit_data.temperature
end

function M.mix_temperature(unit_data, buffer_temperature)
	if not buffer_temperature then return end
	local stored = unit_data.temperature
	if not stored or unit_data.count <= EPSILON or buffer_temperature < stored - TEMPERATURE_EPSILON then
		unit_data.temperature = buffer_temperature
	end
end

local function cool_owned_buffer(unit_data, entity, amount, temperature)
	local segment = entity.get_fluid_segment_fluid(1)
	-- The API changes the shared temperature even when setting only our volume.
	-- Never use it if another storage owns any of that fluid.
	if not segment or segment.amount ~= amount then return amount, temperature end
	entity.set_fluid(1, {name=unit_data.item, amount=amount, temperature=unit_data.temperature})
	local now, actual_temperature = M.buffer(unit_data)
	if amount ~= now then bank(unit_data, amount - now) end
	return now, actual_temperature
end

function M.render_animation(unit_data)
	shared.destroy_render(unit_data.animation)
	unit_data.animation = nil
	local item = unit_data.item
	if not item or unit_data.filter_blocked or not shared.indicators_enabled() then return end
	local entity = unit_data.entity
	local color = prototypes.fluid[item].base_color
	unit_data.animation = rendering.draw_animation {
		animation = "fluid-memory-unit-animation",
		tint = {
			math.min(0.9, color.r + 0.2),
			math.min(0.9, color.g + 0.2),
			math.min(0.9, color.b + 0.2)
		},
		render_layer = "higher-object-above",
		target = entity,
		surface = entity.surface_index
	}.id
end

local function accepts(entity, fluid, native)
	if native == nil then native = entity.get_fluid(1) end
	if native and native.name ~= fluid then return false end
	local current = entity.get_fluid_filter(1)
	if current and current.name == fluid then return true, native or false end
	-- A filter change can redistribute the segment. Never reuse that sample.
	return entity.set_fluid_filter(1, fluid)
end

-- The counter keeps the identity of the consumed item even if the native network refuses the filter.
-- Freeze exchange in that case; never relabel the balance as the other fluid in the segment.
function M.lock(unit_data, fluid, temperature, filter_set)
	if unit_data.item ~= fluid then telemetry.clear(unit_data) end
	unit_data.item = fluid
	-- A rename or old tag can supply a temperature outside the new fluid's
	-- valid range. Do not feed such a value back into a native segment.
	local proto = prototypes.fluid[fluid]
	local value = tonumber(temperature)
	if not value or value ~= value or math.abs(value) == math.huge then value = proto.default_temperature end
	unit_data.temperature = math.max(proto.default_temperature, math.min(value, proto.max_temperature))
	unit_data.previous_total = nil
	unit_data.filter_blocked = not (filter_set or accepts(unit_data.entity, fluid)) or nil
	M.render_animation(unit_data)
end

-- A new lock can be refused by the native segment. Do not publish a selection
-- which the tank did not accept. Existing packed balances keep their identity.
function M.try_lock(unit_data, fluid, temperature, observed)
	local accepted, native = accepts(unit_data.entity, fluid, observed)
	if not accepted then return false end
	M.lock(unit_data, fluid, temperature, true)
	return true, native
end

-- Back to an empty unit without a filter. The counter is dropped: callers make sure it is empty
-- or that its fluid no longer exists.
function M.reset(unit_data)
	telemetry.clear(unit_data)
	unit_data.item, unit_data.filter_blocked = nil, nil
	unit_data.temperature = nil
	unit_data.count, unit_data.residual = 0, nil
	unit_data.previous_total = nil
	unit_data.entity.set_fluid_filter(1, nil)
	M.render_animation(unit_data)
	shared.clear_display_text(unit_data)
	shared.clear_combinator(unit_data.combinator)
	shared.update_power_usage(unit_data, 0)
end

function M.detect_item(unit_data)
	local fluid = unit_data.entity.get_fluid(1)
	if not fluid then return false end
	return M.try_lock(unit_data, fluid.name, fluid.temperature, fluid)
end

-- Drops the record and the hidden parts. `lost`: the unit vanished without an event (logged).
function M.forget(unit_number, unit_data, lost)
	registry.set(storage.fluid_units, unit_number, nil)
	shared.clear_warning(unit_data)
	parts.release(unit_data)
	shared.destroy_render(unit_data.text)
	shared.destroy_render(unit_data.animation)
	if lost and unit_data.item and (unit_data.count or 0) > 0 then
		log(string.format("fluid memory unit %s disappeared without an event: lost %s x %s",
			unit_number, unit_data.count, unit_data.item))
	end
end

-- False if the unit is gone. Lost hidden parts are recreated instead of deleting the unit.
function M.ensure_valid(unit_data, unit_number)
	return parts.ensure(M, unit_data, unit_number)
end

function M.refresh_indicators(unit_data)
	shared.clear_warning(unit_data)
	M.render_animation(unit_data)
	shared.clear_display_text(unit_data)
	if unit_data.item and shared.indicators_enabled() then shared.update_display_text(unit_data, M.total(unit_data)) end
end

function M.update_exterior(unit_data, total, force)
	shared.publish_signal(unit_data, "fluid", unit_data.item, "normal", total, force)
	shared.update_display_text(unit_data, total)
	shared.update_power_usage(unit_data, total)
end

local function publish(unit_data, total, force, service)
	local previous = unit_data.previous_total
	if service and shared.indicators_enabled() then
		if not shared.get_render(unit_data.text) then unit_data.text = nil end
		if not shared.get_render(unit_data.animation) then M.render_animation(unit_data) end
	end
	if force or service or not previous or (total ~= previous and (math.abs(total-previous) > EPSILON or
		math.floor(total) ~= math.floor(previous) or math.ceil(total/1000) ~= math.ceil(previous/1000))) then
		M.update_exterior(unit_data, total, force)
	end
end

local function observe(unit, physical, temperature, force, service)
	local total, low = reading.volume(unit.count, physical, unit.residual)
	telemetry.observe(unit, game.tick, total, M.observed_temperature(unit, total, temperature), not force, low)
	publish(unit, total, force, service)
end

function M.update(unit_data, unit_number, force, service)
	if not M.ensure_valid(unit_data, unit_number) then return end
	local accepted, native = true, nil
	if unit_data.item then accepted, native = accepts(unit_data.entity, unit_data.item) end
	if not accepted then
		if not unit_data.filter_blocked then
			unit_data.filter_blocked = true
			telemetry.rebase(unit_data)
			M.render_animation(unit_data)
		end
		if unit_data.previous_total ~= false or force or service then
			shared.clear_warning(unit_data)
			unit_data.signal_conflict = not shared.clear_combinator(unit_data.combinator) or nil
			shared.update_display_text(unit_data, unit_data.count)
			shared.update_power_usage(unit_data, unit_data.count)
			unit_data.previous_total = false
		end
		return
	elseif unit_data.filter_blocked then
		unit_data.filter_blocked, unit_data.previous_total = nil, nil
		M.render_animation(unit_data)
	end
	if not force and not shared.has_power(unit_data) then
		if unit_data.item then
			local amount, physical_temperature = M.buffer(unit_data, native)
			observe(unit_data, amount, physical_temperature, false, service)
		end
		return
	end
	if not unit_data.item then
		accepted, native = M.detect_item(unit_data)
		if not accepted then return end
	end

	local entity = unit_data.entity
	local item = unit_data.item
	local comfortable = unit_data.comfortable
	local amount, buffer_temperature = M.buffer(unit_data, native)
	if amount > EPSILON then M.mix_temperature(unit_data, buffer_temperature) end

	local moved = 0
	if amount > comfortable then
		local removed = entity.extract_fluid {name = item, amount = amount - comfortable} -- Factorio 2.1: remove_fluid{} renamed
		bank(unit_data, removed)
		moved = removed
	elseif amount < comfortable and unit_data.count > EPSILON then
		local to_add = math.min(comfortable - amount, unit_data.count)
		if to_add > EPSILON then
			local added = entity.insert_fluid {name = item, amount = to_add, temperature = unit_data.temperature}
			bank(unit_data, -added)
			moved = added
		end
	end
	-- A native transfer changes the segment total; the tank is then assigned
	-- its share. The return value is not necessarily the tank's local delta.
	if moved > 0 then amount, buffer_temperature = M.buffer(unit_data) end
	if amount > EPSILON and buffer_temperature and buffer_temperature - unit_data.temperature > TEMPERATURE_EPSILON then
		amount, buffer_temperature = cool_owned_buffer(unit_data, entity, amount, buffer_temperature)
	end
	-- The exchange threshold is not a write-off. A positive remainder can
	-- accumulate into a transferable amount or leave with a mined tank.
	if unit_data.count < 0 then unit_data.count, unit_data.residual = 0, nil end

	observe(unit_data, amount, amount > EPSILON and buffer_temperature or nil, force, service)
end

-- Banks just this tank's share, leaving the rest of the segment in the network.
function M.pre_mined(unit_data)
	local fluid = unit_data.entity.get_fluid(1)
	if not fluid or fluid.amount <= 0 then return end
	-- A tank can fill before the first powered update has locked it.
	if not unit_data.item then
		M.lock(unit_data, fluid.name, fluid.temperature)
		fluid = unit_data.entity.get_fluid(1)
	end
	if not fluid or fluid.name ~= unit_data.item then return end
	M.mix_temperature(unit_data, fluid.temperature)
	bank(unit_data, unit_data.entity.extract_fluid {name = fluid.name, amount = fluid.amount})
end

-- Contents of a packed unit. Renamed fluids follow recorded migrations.
function M.restore_from_tags(unit_data, tags)
	local count = shared.packed_amount(tags.count)
	local residual = tags.pds_fluid_residual
	if not count or (residual ~= nil and not (type(residual) == "number" and math.abs(residual) <= count * 2^-52)) then
		return shared.retain_stock(unit_data.entity, tags, "invalid packed fluid amount")
	end
	if residual then
		count, residual = reading.merge_volume(0, nil, count, residual)
		if not count then return shared.retain_stock(unit_data.entity, tags, "packed fluid amount overflow") end
	end
	local fluid, reason = shared.resolve("fluid", tags.name, fluid_exists, tags.pds_fluid_revision)
	if not fluid then
		if count > 0 and reason ~= "removed" then return shared.retain_stock(unit_data.entity, tags, "unresolved packed fluid") end
		game.print {"mod-gui.migrated-fluid", shared.compactify(count), tags.name}
		return
	end
	M.lock(unit_data, fluid, tags.temperature)
	unit_data.count, unit_data.residual = count, residual
end

-- Brings the unit up to date: power, exterior, fluid detection.
function M.refresh(unit_data, unit_number)
	if unit_data.item or M.detect_item(unit_data) then
		M.update(unit_data, unit_number, true)
	else
		shared.clear_combinator(unit_data.combinator)
		shared.update_power_usage(unit_data, 0)
	end
end

-- One record per body, even when an earlier clone handler opened its native GUI.
local function new_record(entity, source)
	return parts.register(M, storage.fluid_units, {entity=entity, comfortable=M.comfortable(entity)}, source)
end

function M.register(entity, tags)
	local unit_data = new_record(entity)
	shared.restore_packed(M, unit_data, tags)
	M.refresh(unit_data, entity.unit_number)
	return unit_data
end

-- Revalidates a stored unit after a configuration change (mod update, prototype migrations).
function M.migrate(unit_number, unit_data, revision_before_change)
	if not parts.prepare_migration(M, unit_data, unit_number) then return end
	unit_data.comfortable = M.comfortable(unit_data.entity)
	-- Render objects were cleared by the caller.
	unit_data.text, unit_data.shown, unit_data.animation = nil, nil, nil

	if unit_data.item then
		local old = unit_data.item
		local fluid = shared.resolve("fluid", old, fluid_exists, revision_before_change)
		if fluid then
			-- A refused rename is retried against the new ID, even if the old ID has been reused.
			M.lock(unit_data, fluid, unit_data.temperature)
		else
			game.print {"mod-gui.migrated-fluid", shared.compactify(unit_data.count), unit_data.item}
			M.reset(unit_data)
		end
	end
	M.refresh(unit_data, unit_number)
end

-- Early observation may already have banked fluid on the destination.
-- Decide identity and both words of the sum before mutating that balance.
local function merge_clone(unit, source)
	local occupied = unit.count > 0
	local count, low = reading.merge_volume(unit.count, unit.residual, source.count, source.residual)
	if not count or (occupied and unit.item ~= source.item) then
		if source.count > 0 then
			shared.retain_stock(unit.entity, {name=source.item, temperature=source.temperature,
				count=source.count, pds_fluid_residual=source.residual}, "cloned fluid conflicts with the destination balance")
		end
		return
	end
	local temperature = source.temperature
	if occupied and unit.temperature then
		temperature = source.count > 0 and temperature and math.min(temperature, unit.temperature) or unit.temperature
	end
	unit.count, unit.residual = count, low
	M.lock(unit, source.item, temperature)
end

-- Cloned unit or one of its hidden parts (clone_area clones all of them, in any order).
function M.on_cloned(source, destination)
	local name = source.name
	if name == M.name then
		local source_data = storage.fluid_units[source.unit_number]
		local unit_data = storage.fluid_units[destination.unit_number] or new_record(destination, source_data)
		if source_data then
			parts.note_body_clone(source, destination)
			if source_data.item then merge_clone(unit_data, source_data) end
		end
		M.refresh(unit_data, destination.unit_number)
		return
	end

	local position = destination.position
	if name == M.combinator_name then
		position = {position.x, position.y - combinator_offset_y}
	end
	parts.adopt_cloned_part(M, storage.fluid_units, source, destination, position)
end

-- Mined unit: the unit item in the buffer is replaced by a packed unit with the contents.
function M.pack(unit_data, entity, buffer)
	if not buffer then return end -- destruction still loses the contents
	-- Bank the physical share once, while the tank is still valid. The engine
	-- redistributes the remaining segment on removal; never pack that residue.
	M.pre_mined(unit_data)
	local item, temperature, count = unit_data.item, unit_data.temperature, unit_data.count or 0
	if not (item and count > 0) then return end

	temperature = temperature or prototypes.fluid[item].default_temperature
	shared.pack_mined(entity, buffer, {
		name = M.packed_name,
		count = 1,
		quality = entity.quality.name,
		health = entity.health / entity.max_health,
		tags = {name = item, count = count, temperature = temperature,
			pds_fluid_residual = unit_data.residual, pds_fluid_revision = shared.revision("fluid")},
		custom_description = {
			"item-description.fluid-memory-unit-with-tags",
			shared.compactify(count),
			item,
			string.format("%.1f", temperature)
		}
	})
end

return M
