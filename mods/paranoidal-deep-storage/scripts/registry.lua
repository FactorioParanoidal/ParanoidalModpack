-- The saved registries are authoritative. Published phase lists are immutable:
-- a visit can register, replace or remove a body while an old list is running.
local slots = require("scripts.shared").update_slots
local M = {}
local indexes = {}

function M.invalidate(units)
	indexes[units] = nil
end

local function changed(index, slot)
	local p = index.pending[slot]
	if not p then p = {}; index.pending[slot] = p end
	return p
end

function M.set(units, id, record)
	local old = units[id]
	if old == record then return end
	local first = not old and next(units) == nil
	units[id] = record
	local index = indexes[units]
	if index then
		if old and record then
			-- Assignment does not move a key. A phase change needs its global position.
			if old.lag_id ~= record.lag_id then indexes[units] = nil end
		elseif old and old.lag_id ~= nil then
			local p = changed(index, old.lag_id)
			if not p.removed then p.removed = {} end
			p.removed[id] = true
			-- Keep one predecessor for repeated build / undo / build at the
			-- tail. Any earlier loss still takes the conservative rebuild path.
			if index.tail == id then index.tail, index.previous = index.previous, nil
			elseif index.previous == id then index.previous = nil end
		elseif record and record.lag_id ~= nil then
			local p = index.pending[record.lag_id]
			-- Only append when the native iterator actually placed this key after the
			-- known last key. Low/sparse keys, reinsertion and a lost tail can fall back.
			if index.tail and next(units, index.tail) == id and next(units, id) == nil
				and not (p and p.removed and p.removed[id]) then
				p = p or changed(index, record.lag_id)
				p[#p+1] = id
				index.previous, index.tail = index.tail, id
			else indexes[units] = nil end
		else indexes[units] = nil end
	end
	local last = not record and next(units) == nil
	if last then indexes[units] = nil end
	if M.population_changed and (first or last) then M.population_changed() end
end

function M.due(units, slot)
	local index = indexes[units]
	if not index then
		index = {pending={}}
		for i = 0, slots-1 do index[i] = {} end
		for id, unit in pairs(units) do
			local bucket = index[unit.lag_id]
			if bucket then bucket[#bucket+1] = id end
			index.previous, index.tail = index.tail, id
		end
		indexes[units] = index
	else
		local p = index.pending[slot]
		if p then
			local bucket = {}
			local removed = p.removed
			for _, id in ipairs(index[slot]) do
				if not (removed and removed[id]) then bucket[#bucket+1] = id end
			end
			for _, id in ipairs(p) do
				if not (removed and removed[id]) then bucket[#bucket+1] = id end
			end
			index[slot], index.pending[slot] = bucket, nil
		end
	end
	return index[slot]
end

return M
