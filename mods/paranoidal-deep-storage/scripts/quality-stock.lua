-- Optional one-item, many-qualities bank. unit.count is the SUM of the deep
-- balances, never a second spendable balance. Native stock is not persisted here.
local shared = require "scripts.shared"
local reading = require "scripts.amount"
local M = {modes={"mixed", "low", "high", "most", "fixed"}}
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil

function M.unlocked(force)
	local tech = force.technologies["pds-quality-optimization"]
	return tech and tech.researched or false
end

-- Use the native quality order, including distinct level-zero defects. Hidden
-- qualities aren't advertised, but a real stack or an old balance still counts.
local rank, visible
function M.qualities()
	if not rank then
		rank, visible = {}, {}
		local index = 0
		for name, prototype in pairs(prototypes.quality) do
			index = index + 1
			rank[name] = index
			if not prototype.hidden then visible[#visible+1] = name end
		end
	end
	return visible
end

local function before(a, b) return rank[a.quality] < rank[b.quality] end

function M.mode_index(mode)
	for i, key in ipairs(M.modes) do if key == mode then return i end end
	return 1
end

function M.volume(unit, quality)
	local a = unit.archive
	if not a or not unit.multi then return a end
	return a.volumes[quality]
end

-- All mutations of the multi bank, including manual withdrawals, go through here.
function M.credit(unit, quality, delta)
	if delta == 0 then return end
	local bank = unit.multi.stock
	local n = (bank[quality] or 0) + delta
	bank[quality] = n > 0 and n or nil
	unit.count = unit.count + delta
end

function M.enable(unit)
	local q, a, auto = unit.quality, unit.archive, unit.archive_auto
	unit.multi = {mode="mixed", stock={}}
	if unit.count > 0 then unit.multi.stock[q] = unit.count end
	if a then unit.archive = {count=a.count, reference=a.reference, item=a.item, volumes={[a.quality]=a}} end
	if auto and auto.held and q then auto.holds, auto.held = {[q]=auto.held}, nil end
end

-- Combining two tiers into one is never a way to turn the mode off.
function M.single(unit, snapshot)
	if snapshot.foreign or #snapshot.rows > 1 then return false end
	-- Before the first powered visit, there is no lock to match against.
	-- A switch here must not bind to one incoming stack and spill the others.
	if not unit.item then return unit.inventory.is_empty() or not unit.inventory.get_contents()[2] end
	local a, q = unit.archive, nil
	if a then
		q = next(a.volumes)
		if next(a.volumes, q) then return false end
	end
	for _, row in ipairs(snapshot.rows) do
		if q and q ~= row.quality then return false end
		q = row.quality
	end
	return true, q or unit.quality
end

function M.disable(unit, q)
	local auto = unit.archive_auto
	if auto and auto.holds then auto.held, auto.holds = auto.holds[q], nil end
	unit.archive = M.volume(unit, q)
	unit.multi, unit.active_qualities = nil, nil
end

-- Count-only callers need neither the deep bank nor a sorted distribution.
function M.physical(unit)
	local n = 0
	for _, entry in ipairs(unit.inventory.get_contents()) do
		if entry.name == unit.item then n = n + entry.count end
	end
	return n
end

-- Only the scheduler and circuit publisher require ordered rows. get_contents
-- returns fresh value tables; reuse them without retaining a native stack.
function M.read(unit, unordered)
	if not unordered then M.qualities() end
	local rows, by, physical, foreign = {}, {}, 0, false
	local bank = unit.multi.stock
	if unit.item and not unit.archive_job then
		for _, entry in ipairs(unit.inventory.get_contents()) do
			if entry.name ~= unit.item then foreign = true
			else
				local q, n = entry.quality, entry.count
				entry.total, entry.low = reading.items(bank[q] or 0, n)
				entry.physical = n
				by[q], rows[#rows+1], physical = entry, entry, physical + n
			end
		end
	end
	for q, n in pairs(bank) do
		if not by[q] then
			local row = {quality=q, total=n, physical=0}
			by[q], rows[#rows+1] = row, row
		end
	end
	if not unordered and #rows > 1 then table.sort(rows, before) end
	return {rows=rows, by=by, physical=physical, foreign=foreign}
end

-- Visit slots in native order. Stop as soon as every requested item was
-- actually debited, not at an empty slot or a partially worn stack.
function M.bank(unit, inventory, requested, by)
	local room = min(requested, shared.item_room(unit))
	if room <= 0 or unit.output_only then return 0 end
	local moved = 0
	for i = 1, #inventory do
		local stack = inventory[i]
		if stack.valid_for_read and stack.name == unit.item then
			local q = stack.quality.name
			local row = by and by[q]
			local need = by and min(room, row and row.excess or 0) or room
			if need > 0 and shared.storable_stack(stack) then
				local count = stack.count
				local n = min(count, need)
				if n == count then stack.clear() else stack.count = count - n end
				M.credit(unit, q, n)
				if row then row.excess, row.physical = row.excess - n, row.physical - n end
				room, moved = room - n, moved + n
				if room == 0 then break end
			end
		end
	end
	return moved
end

-- Reserve room for incoming tiers even on passive providers. In mixed mode
-- keep at least one stack of each present tier, including in storage chests.
function M.slots(unit, tiers)
	local budget = unit.comfortable / unit.stack_size
	if unit.multi.mode == "mixed" then budget = max(budget, tiers) end
	return min(budget, shared.buffer_slots - min(#M.qualities(), shared.buffer_slots / 2))
end

function M.targets(rows, mode, pin, slots, size)
	local out, n = {}, #rows
	if n == 0 or slots <= 0 then return out end
	if mode ~= "mixed" or n == 1 then
		local pick = rows[mode == "high" and n or 1]
		if mode == "fixed" then
			pick = nil
			for _, row in ipairs(rows) do if row.quality == pin then pick = row; break end end
		elseif mode == "most" then
			for i = 2, n do
				local r = rows[i]
				if reading.above(r.total, r.low, pick.total, pick.low) then pick = r end
			end
		end
		if pick then out[pick.quality] = min(pick.total, slots * size) end
		return out
	end
	-- Grant complete round-robin passes together. A partial stack occupies a
	-- whole slot; only unmet demand participates in the next pass.
	local active = rows
	while slots > 0 and n > 0 do
		local rounds, take, keep = max(1, floor(slots/n)), min(n, slots), 0
		local pending
		for i = 1, take do
			local row = active[i]
			local q = row.quality
			local previous = out[q] or 0
			local grant = min(row.total - previous, rounds * size)
			out[q] = previous + grant
			slots = slots - ceil(grant / size)
			if out[q] < row.total and slots > 0 then
				pending = pending or (active ~= rows and active or {})
				keep = keep + 1
				pending[keep] = row
			end
		end
		n, active = keep, pending
	end
	return out
end

function M.exchange(unit, snapshot)
	local rows, m = snapshot.rows, unit.multi
	if #rows == 0 then return end
	local slots, size = M.slots(unit, #rows), unit.stack_size
	if #rows == 1 then
		local row = rows[1]
		local target = m.mode == "fixed" and row.quality ~= m.pin and 0 or min(row.total, slots * size)
		if row.physical == target then return end
	elseif m.mode == "mixed" and unit.count == 0 and snapshot.physical <= (slots - #rows + 1) * size then
		-- Even allowing one partial stack per tier, everything fits.
		return
	end
	local targets = M.targets(rows, m.mode, m.pin, slots, size)
	local excess, deficit = 0, false
	for _, row in ipairs(rows) do
		row.excess = row.physical - (targets[row.quality] or 0)
		if row.excess > 0 then excess = excess + row.excess
		elseif row.excess < 0 then deficit = true end
	end
	if excess == 0 and not deficit then return end
	local moved = excess > 0 and M.bank(unit, unit.inventory, excess, snapshot.by) or 0
	snapshot.physical = snapshot.physical - moved
	if deficit then
		for _, row in ipairs(rows) do
			local q = row.quality
			local wanted = min(-row.excess, m.stock[q] or 0, 4294967295)
			if wanted > 0 then
				local n = unit.inventory.insert{name=unit.item, quality=q, count=wanted}
				M.credit(unit, q, -n)
				row.physical = row.physical + n
				snapshot.physical, moved = snapshot.physical + n, moved + n
			end
		end
	end
	if moved > 0 then unit.inventory.sort_and_merge() end
end

-- Each archive transaction replaces exactly one volume. All other volumes
-- remain charged and protected, including while the selected one is thawing.
function M.finish(unit, job, now)
	local q = job.quality
	local a = unit.archive or {item=unit.item, volumes={}, count=0, reference=0}
	local old = a.volumes[q]
	local n = job.amount
	if job.operation == "pack" then
		a.volumes[q] = {item=unit.item, quality=q, count=n+(old and old.count or 0),
			created=old and old.created or now, appended=old and now or nil, reference=job.merged_reference or job.reference}
		M.credit(unit, q, -n)
		a.count = a.count + n
	else
		M.credit(unit, q, n)
		if old.count == n then a.volumes[q] = nil
		else -- A prototype migration combined two volumes while this job was running.
			old.count, old.reference = old.count - n, max(0, old.reference - job.reference)
		end
		a.count = a.count - n
	end
	a.reference = 0
	for _, volume in pairs(a.volumes) do a.reference = a.reference + volume.reference end
	unit.archive = a.count > 0 and a or nil
end

function M.pack(unit, tags)
	local stock = {}
	for q, count in pairs(unit.multi.stock) do stock[q] = count end
	if unit.archive then
		for q, v in pairs(unit.archive.volumes) do stock[q] = (stock[q] or 0) + v.count end
	end
	tags.pds_quality_stock, tags.pds_priority, tags.pds_pin = stock, unit.multi.mode, unit.multi.pin
end

local function resolver(unit, revision)
	local names = {}
	local function exists(name) return prototypes.quality[name] ~= nil end
	return function(q)
		if not q then return nil end
		if not names[q] then
			local name = shared.resolve("quality", q, exists, revision)
			if not name then game.print{"mod-gui.memory-removed-quality", unit.entity.unit_number, tostring(q)} end
			names[q] = name or "normal"
		end
		return names[q]
	end
end

-- Validate the whole manifest and its redundant sum before committing any part.
function M.restore(unit, tags, count)
	if type(tags.pds_quality_stock) ~= "table" then return false end
	local resolve = resolver(unit, tags.pds_quality_revision)
	local stock, left = {}, count
	for key, value in pairs(tags.pds_quality_stock) do
		local n = shared.packed_item_count(value)
		if type(key) ~= "string" or key == "" or not n or n == 0 or n > left then return false end
		local q = resolve(key)
		stock[q], left = (stock[q] or 0) + n, left - n
	end
	if left ~= 0 then return false end
	local mode = M.modes[M.mode_index(tags.pds_priority)]
	local pin = type(tags.pds_pin) == "string" and resolve(tags.pds_pin) or nil
	if mode == "fixed" and not pin then mode = "mixed" end
	unit.multi = {stock=stock, mode=mode, pin=pin}
	return true
end

function M.migrate(unit, item, revision)
	local resolve = resolver(unit, revision)
	local m, a, job, c = unit.multi, unit.archive, unit.archive_job, unit.archive_auto
	local stock, distinct = {}, 0
	for key, n in pairs(m.stock) do
		local q = resolve(key)
		if not stock[q] then distinct = distinct + 1 end
		stock[q] = (stock[q] or 0) + n
	end
	m.stock, m.pin = stock, resolve(m.pin)
	if job then
		job.quality = resolve(job.quality)
		-- No native stock during a job; the usual observation is suspended.
		unit.active_qualities = distinct
	end
	if c and c.last then c.last = resolve(c.last) end
	if c and c.holds then
		local holds = {}
		for key, hold in pairs(c.holds) do holds[resolve(key)] = hold end
		c.holds = holds
	end
	if not a then return end
	local volumes = {}
	for key, v in pairs(a.volumes) do
		local q = resolve(key)
		local prior = volumes[q]
		v.item, v.quality = item, q
		if prior then
			v.count, v.reference = v.count + prior.count, v.reference + prior.reference
			v.appended = max(v.appended or v.created, prior.appended or prior.created)
			v.created = min(v.created, prior.created)
		end
		volumes[q] = v
	end
	a.item, a.volumes = item, volumes
	if job and job.operation == "pack" and volumes[job.quality] then
		local v = volumes[job.quality]
		job.merged_reference = v.reference + shared.nominal_power_usage(unit, v.count + job.amount)
			- shared.nominal_power_usage(unit, v.count)
	end
end

return M
