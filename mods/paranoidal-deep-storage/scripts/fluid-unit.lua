-- State and behaviour of one fluid memory unit: storage.fluid_units[unit_number] = unit_data.
--
-- unit_data fields:
--   entity, powersource, combinator - the tank and its hidden parts
--   item         - locked fluid (nil while the unit is empty)
--   temperature  - temperature of everything stored in the unit
--   count        - fluid in the counter, outside the tank
--   comfortable  - amount kept in the tank
--   previous_total - last total shown on the combinator/text
--   power, power_stacks, power_factor - power usage, number of stacks and quality factor (caches)
--   text, animation - render object ids; shown_suffix/number cache the rounded label
--   lag_id       - update slot

local shared = require "scripts.shared"
local registry = require "scripts.registry"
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

function M.combinator_position(position)
	return {position.x, position.y + combinator_offset_y}
end

local function attach_parts(unit_data)
	shared.attach_powersource(unit_data, M.powersource_name)
	shared.attach_combinator(unit_data, M.combinator_name, M.combinator_position(unit_data.entity.position))
end

-- Half of the tank's own volume (the capacity alone may report a whole connected segment).
-- Factorio 2.1: LuaEntity::fluidbox was removed; the fluid box is read on the entity, its volume through get_volume().
function M.comfortable(entity)
	local volume = entity.get_fluid_box_prototype(1).get_volume()
	return 0.5 * math.min(volume, entity.get_fluid_capacity(1))
end

-- Amount and temperature of the locked fluid in the tank.
function M.buffer(unit_data)
	local fluid = unit_data.entity.get_fluid(1)
	if fluid and fluid.name == unit_data.item then return fluid.amount, fluid.temperature end
	return 0, nil
end

-- Everything stored, tank included.
function M.total(unit_data)
	return unit_data.count + M.buffer(unit_data)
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
	if amount ~= now then unit_data.count = unit_data.count + (amount - now) end
	return now, actual_temperature
end

function M.render_animation(unit_data)
	shared.destroy_render(unit_data.animation)
	unit_data.animation = nil
	local item = unit_data.item
	if not item or not shared.indicators_enabled() then return end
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

function M.lock(unit_data, fluid, temperature, filter_set)
	if unit_data.item ~= fluid then telemetry.clear(unit_data) end
	unit_data.item = fluid
	unit_data.temperature = temperature or prototypes.fluid[fluid].default_temperature
	unit_data.previous_total = nil
	-- Factorio 2.1: the filter is set on the entity and is a fluid name (no force flag)
	if not filter_set then unit_data.entity.set_fluid_filter(1, fluid) end
	M.render_animation(unit_data)
end

-- A new lock can be refused by the native segment. Do not publish a selection
-- which the tank did not accept. Existing packed balances keep their identity.
function M.try_lock(unit_data, fluid, temperature)
	local entity = unit_data.entity
	local current = entity.get_fluid_filter(1)
	if not (current and current.name == fluid) and not entity.set_fluid_filter(1, fluid) then return false end
	M.lock(unit_data, fluid, temperature, true)
	return true
end

-- Back to an empty unit without a filter. The counter is dropped: callers make sure it is empty
-- or that its fluid no longer exists.
function M.reset(unit_data)
	telemetry.clear(unit_data)
	unit_data.item = nil
	unit_data.temperature = nil
	unit_data.count = 0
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
	return M.try_lock(unit_data, fluid.name, fluid.temperature)
end

-- Drops the record and the hidden parts. `lost`: the unit vanished without an event (logged).
function M.forget(unit_number, unit_data, lost)
	registry.set(storage.fluid_units, unit_number, nil)
	shared.clear_warning(unit_data)
	shared.release_parts(unit_data)
	shared.destroy_render(unit_data.text)
	shared.destroy_render(unit_data.animation)
	if lost and unit_data.item and (unit_data.count or 0) > EPSILON then
		log(string.format("fluid memory unit %s disappeared without an event: lost %s x %s",
			unit_number, unit_data.count, unit_data.item))
	end
end

-- False if the unit is gone. Lost hidden parts are recreated instead of deleting the unit.
function M.ensure_valid(unit_data, unit_number)
	local entity = unit_data.entity
	if not (entity and entity.valid) then
		M.forget(unit_number, unit_data, true)
		return false
	end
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
		shared.update_power_usage(unit_data, M.total(unit_data))
	end
	return true
end

function M.refresh_indicators(unit_data)
	shared.clear_warning(unit_data)
	M.render_animation(unit_data)
	shared.clear_display_text(unit_data)
	if unit_data.item and shared.indicators_enabled() then shared.update_display_text(unit_data, M.total(unit_data)) end
end

function M.update_exterior(unit_data, total, force)
	local previous = unit_data.previous_total
	unit_data.previous_total = total
	shared.update_combinator(unit_data.combinator, {type = "fluid", name = unit_data.item, quality = "normal"},
		total, not force and previous or nil)
	shared.update_display_text(unit_data, total)
	shared.update_power_usage(unit_data, total)
end

local function publish(unit_data, total, force)
	local previous = unit_data.previous_total
	if force or not previous or (total ~= previous and (math.abs(total-previous) > EPSILON or
		math.floor(total) ~= math.floor(previous) or math.ceil(total/1000) ~= math.ceil(previous/1000))) then
		M.update_exterior(unit_data, total, force)
	end
end

function M.update(unit_data, unit_number, force)
	if not M.ensure_valid(unit_data, unit_number) then return end
	if not force and not shared.has_power(unit_data) then
		if unit_data.item then
			local amount, physical_temperature = M.buffer(unit_data)
			local total = unit_data.count + amount
			telemetry.observe(unit_data, game.tick, total, M.observed_temperature(unit_data, total, physical_temperature), true)
			publish(unit_data, total)
		end
		return
	end
	if not unit_data.item and not M.detect_item(unit_data) then return end

	local entity = unit_data.entity
	local item = unit_data.item
	local comfortable = unit_data.comfortable
	local amount, buffer_temperature = M.buffer(unit_data)
	if amount > EPSILON then M.mix_temperature(unit_data, buffer_temperature) end

	local moved = 0
	if amount > comfortable then
		local removed = entity.extract_fluid {name = item, amount = amount - comfortable} -- Factorio 2.1: remove_fluid{} renamed
		unit_data.count = unit_data.count + removed
		moved = removed
	elseif amount < comfortable and unit_data.count > EPSILON then
		local to_add = math.min(comfortable - amount, unit_data.count)
		if to_add > EPSILON then
			local added = entity.insert_fluid {name = item, amount = to_add, temperature = unit_data.temperature}
			unit_data.count = unit_data.count - added
			moved = added
		end
	end
	-- A native transfer changes the segment total; the tank is then assigned
	-- its share. The return value is not necessarily the tank's local delta.
	if moved > 0 then amount, buffer_temperature = M.buffer(unit_data) end
	if amount > EPSILON and buffer_temperature and buffer_temperature - unit_data.temperature > TEMPERATURE_EPSILON then
		amount, buffer_temperature = cool_owned_buffer(unit_data, entity, amount, buffer_temperature)
	end
	if unit_data.count < EPSILON then unit_data.count = 0 end

	local total = unit_data.count + amount
	local temperature = M.observed_temperature(unit_data, total, amount > EPSILON and buffer_temperature or nil)
	telemetry.observe(unit_data, game.tick, total, temperature, not force)
	publish(unit_data, total, force)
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
	unit_data.count = unit_data.count + unit_data.entity.extract_fluid {name = fluid.name, amount = fluid.amount}
end

-- Contents of a packed unit. Renamed fluids follow recorded migrations.
function M.restore_from_tags(unit_data, tags)
	local count = shared.packed_amount(tags.count)
	local fluid = shared.resolve("fluid", tags.name, fluid_exists, tags.pds_fluid_revision)
	if not fluid then
		game.print {"mod-gui.migrated-fluid", shared.compactify(count), tags.name}
		return
	end
	local temperature = tonumber(tags.temperature)
	if temperature and (temperature ~= temperature or math.abs(temperature) == math.huge) then temperature = nil end
	M.lock(unit_data, fluid, temperature)
	unit_data.count = count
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
local function new_record(entity)
	local unit_number = entity.unit_number
	local unit_data = {
		entity = entity,
		count = 0,
		comfortable = M.comfortable(entity),
		lag_id = math.random(0, shared.update_slots - 1)
	}
	attach_parts(unit_data)
	registry.set(storage.fluid_units, unit_number, unit_data)
	script.register_on_object_destroyed(entity)
	return unit_data
end

function M.register(entity, tags)
	local unit_data = new_record(entity)
	if tags and tags.name then M.restore_from_tags(unit_data, tags) end
	M.refresh(unit_data, entity.unit_number)
	return unit_data
end

-- Revalidates a stored unit after a configuration change (mod update, prototype migrations).
function M.migrate(unit_number, unit_data, revision_before_change)
	unit_data.count = unit_data.count or 0
	-- Caches: the quality chain, the setting or the power source may have changed.
	unit_data.power, unit_data.power_factor = nil, nil
	shared.separate_shared_parts(unit_data)
	if not M.ensure_valid(unit_data, unit_number) then return end
	local entity = unit_data.entity
	script.register_on_object_destroyed(entity)
	unit_data.comfortable = M.comfortable(entity)
	if not unit_data.lag_id or unit_data.lag_id >= shared.update_slots then
		unit_data.lag_id = math.random(0, shared.update_slots - 1)
	end
	-- Render objects were cleared by the caller.
	unit_data.text, unit_data.shown, unit_data.animation = nil, nil, nil

	if unit_data.item then
		local old = unit_data.item
		local fluid = shared.resolve("fluid", old, fluid_exists, revision_before_change)
		local filter_set
		if fluid and fluid ~= old and fluid_exists(old) then
			local native = entity.get_fluid(1)
			filter_set = (not native or native.name == fluid) and entity.set_fluid_filter(1, fluid)
			if not filter_set then fluid = old end
		end
		if fluid then
			M.lock(unit_data, fluid, unit_data.temperature, filter_set)
		else
			game.print {"mod-gui.migrated-fluid", shared.compactify(unit_data.count), unit_data.item}
			M.reset(unit_data)
		end
	end
	M.refresh(unit_data, unit_number)
end

-- Cloned unit or one of its hidden parts (clone_area clones all of them, in any order).
function M.on_cloned(source, destination)
	local name = source.name
	if name == M.name then
		local source_data = storage.fluid_units[source.unit_number]
		local unit_data = storage.fluid_units[destination.unit_number] or new_record(destination)
		if source_data then
			shared.note_body_clone(source, destination)
			-- Early observation may already have moved physical surplus into this record.
			unit_data.count = unit_data.count + source_data.count
			if source_data.item then M.lock(unit_data, source_data.item, source_data.temperature) end
		end
		M.refresh(unit_data, destination.unit_number)
		return
	end

	local position = destination.position
	if name == M.combinator_name then
		position = {position.x, position.y - combinator_offset_y}
	end
	shared.adopt_cloned_part(M, storage.fluid_units, source, destination, position)
end

-- Mined unit: the unit item in the buffer is replaced by a packed unit with the contents.
function M.pack(unit_data, entity, buffer)
	if not buffer then return end -- destruction still loses the contents
	-- Bank the physical share once, while the tank is still valid. The engine
	-- redistributes the remaining segment on removal; never pack that residue.
	M.pre_mined(unit_data)
	local item, temperature, count = unit_data.item, unit_data.temperature, unit_data.count or 0
	if not (item and count > EPSILON) then return end

	temperature = temperature or prototypes.fluid[item].default_temperature
	shared.pack_mined(entity, buffer, {
		name = M.packed_name,
		count = 1,
		quality = entity.quality.name,
		health = entity.health / entity.max_health,
		tags = {name = item, count = count, temperature = temperature, pds_fluid_revision = shared.revision("fluid")},
		custom_description = {
			"item-description.fluid-memory-unit-with-tags",
			shared.compactify(count),
			item,
			string.format("%.1f", temperature)
		}
	})
end

return M
