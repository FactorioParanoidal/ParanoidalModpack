-- Pollution sensor: the signal tpr-pollution put into a constant combinator gets the pollution of its
-- chunk once per second. Only slots that still hold the signal, in manual sections, are written;
-- a combinator without the signal is forgotten. 12 buckets, one every 5 ticks.
local C = require("shared.config")

local S = {}

S.INTERVAL = 5
S.BUCKETS = 12

function S.init()
	storage.sensors = storage.sensors or {}
	storage.sensor_buckets = storage.sensor_buckets or {}
	for bucket = 0, S.BUCKETS - 1 do
		storage.sensor_buckets[bucket] = storage.sensor_buckets[bucket] or {}
	end
	storage.sensor_next = storage.sensor_next or 0
end

local function is_ours(filter)
	local value = filter and filter.value
	return value ~= nil and value.type == "virtual" and value.name == C.SIGNAL
end

-- Positions {section, slot} of our signal in manual sections.
local function find_slots(behavior)
	local slots
	for section_index = 1, behavior.sections_count do
		local section = behavior.get_section(section_index)
		if section and section.is_manual then
			for slot = 1, section.filters_count do
				if is_ours(section.get_slot(slot)) then
					slots = slots or {}
					slots[#slots + 1] = { section_index, slot }
				end
			end
		end
	end
	return slots
end

local function forget(unit)
	local sensor = storage.sensors[unit]
	if sensor then
		storage.sensor_buckets[sensor.bucket][unit] = nil
		storage.sensors[unit] = nil
	end
end

local function write(entity, behavior, slots)
	local surface = entity.surface
	local value = surface.pollutant_type and math.floor(surface.get_pollution(entity.position)) or 0
	local index, section, filter_count
	for i, place in ipairs(slots) do
		if index ~= place[1] then
			index = place[1]
			if index > behavior.sections_count then return false end
			section = behavior.get_section(index)
			if not (section and section.is_manual) then return false end
			filter_count = section.filters_count
		end
		if place[2] > filter_count then return false end
		local filter = section.get_slot(place[2])
		if not is_ours(filter) then return false end
		if filter.min ~= value then
			section.set_slot(place[2], { value = filter.value, min = value })
			-- An immediate slot event can remove the owner or replace the section.
			if i < #slots and not behavior.valid then return false end
			index = nil
		end
	end
	return true
end

-- (Re)registers a constant combinator after it was built, pasted, cloned or its GUI closed.
function S.check(entity)
	if not (entity and entity.valid and entity.type == "constant-combinator") then return end
	local unit = entity.unit_number
	if not unit then return end
	local behavior = entity.get_control_behavior()
	local slots = behavior and find_slots(behavior)
	if not slots then
		forget(unit)
		return
	end
	local sensor = storage.sensors[unit]
	if sensor then
		sensor.entity, sensor.slots = entity, slots
	else
		local bucket = storage.sensor_next % S.BUCKETS
		storage.sensor_next = storage.sensor_next + 1
		storage.sensors[unit] = { entity = entity, slots = slots, bucket = bucket }
		storage.sensor_buckets[bucket][unit] = true
		script.register_on_object_destroyed(entity)
	end
	write(entity, behavior, slots)
end

function S.on_destroyed(unit)
	if unit then forget(unit) end
end

function S.tick(tick)
	local bucket = storage.sensor_buckets[math.floor(tick / S.INTERVAL) % S.BUCKETS]
	if not bucket or next(bucket) == nil then return end
	local sensors = storage.sensors
	for unit in pairs(bucket) do
		local sensor = sensors[unit]
		local entity = sensor and sensor.entity
		if not (entity and entity.valid) then
			forget(unit)
		else
			local behavior = entity.get_control_behavior()
			if behavior and behavior.enabled then
				if not write(entity, behavior, sensor.slots) then
					-- The signal was moved or removed outside of our events: look again.
					S.check(entity)
				end
			end
		end
	end
end

return S
