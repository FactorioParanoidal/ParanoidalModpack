-- Both registries keep their original save layout and iteration order. Indexes are
-- local, and a change to one kind does not rebuild the other kind's schedule.
local slots = require("scripts.shared").update_slots
local M = {}
local indexes = {}

function M.invalidate(units)
	indexes[units] = nil
end

function M.set(units, id, record)
	local old = units[id]
	if old == record then return end
	local first = not old and next(units) == nil
	units[id] = record
	local index = indexes[units]
	if index then
		if old and old.lag_id ~= nil then index[old.lag_id] = nil end
		if record and record.lag_id ~= nil then index[record.lag_id] = nil end
	end
	if M.population_changed and (first or (not record and next(units) == nil)) then M.population_changed() end
end

function M.due(units, slot)
	local index = indexes[units]
	if not index then index = {}; indexes[units] = index end
	if not index[slot] then
		-- Rebuild all missing phases in one ordered traversal. Never change an
		-- array in place: an update may remove a unit while its phase is running.
		local dirty = {}
		for i = 0, slots - 1 do
			if not index[i] then local bucket = {}; dirty[i], index[i] = bucket, bucket end
		end
		for id, record in pairs(units) do
			local bucket = dirty[record.lag_id]
			if bucket then bucket[#bucket + 1] = id end
		end
	end
	return index[slot]
end

return M
