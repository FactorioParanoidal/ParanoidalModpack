-- Only the temporary leg belongs to a dispatch. Never rewrite a train group's
-- base schedule to cancel a delivery or send a train to a refueler.
local orders = {}
local compare = require('util').table.compare

function orders.has_base(schedule)
	for i = schedule.get_record_count(), 1, -1 do
		local record = schedule.get_record({schedule_index = i})
		if record and not record.temporary and not record.created_by_interrupt and record.station then return true end
	end
	return false
end

function orders.points_at(record, stop)
	if not (record and record.temporary and not record.created_by_interrupt and record.rail
		and record.rail.valid and stop and stop.valid and record.rail == stop.connected_rail
		and record.rail_direction == stop.connected_rail_direction) then return false end
	local waits = record.wait_conditions
	return waits and #waits == 1 and waits[1].type == 'time' and waits[1].ticks == 1 or false
end

-- Compare two *engine* rows, including waits. A listener can change an order
-- in place without changing its destination, record count or train id.
function orders.same_record(a, b)
	return a and b and a.station == b.station and a.rail == b.rail
		and (not a.rail or (a.rail.valid and a.rail_direction == b.rail_direction))
		and (not a.temporary) == (not b.temporary)
		and (not a.created_by_interrupt) == (not b.created_by_interrupt)
		and (a.allows_unloading ~= false) == (b.allows_unloading ~= false)
		and compare(a.wait_conditions or {}, b.wait_conditions or {})
end

function orders.same_rows(schedule, rows)
	if not schedule.valid or schedule.get_record_count() ~= #rows then return false end
	local actual = schedule.get_records() or {}
	for i, row in ipairs(rows) do
		if not orders.same_record(actual[i], row) then return false end
	end
	return true
end

-- A listener can edit a route without replacing the train or changing
-- dispatcher status. Keep this witness local to one handoff.
function orders.capture_route(entity)
	if not (entity and entity.valid) then return end
	local schedule = entity.get_schedule()
	return {schedule = schedule, group = entity.group, manual = entity.manual_mode,
		current = schedule.current, rows = schedule.get_records() or {}}
end

function orders.unchanged(entity, route)
	return route and entity.valid and route.schedule.valid and entity.group == route.group
		and entity.manual_mode == route.manual and route.schedule.current == route.current
		and orders.same_rows(route.schedule, route.rows)
end

-- A rebuilt train has no booking that proves who owns an inherited leg.
-- A permanent depot row *now* is not authority to delete a later waypoint.
function orders.depot_route(entity, stop)
	local route = orders.capture_route(entity)
	if not route or not stop.valid then return end
	local current = route.rows[route.current]
	if not current or current.station ~= stop.backer_name then return end
	for _, row in ipairs(route.rows) do
		if row.temporary or row.created_by_interrupt then return end
	end
	return route
end

-- An AddRecordData is not an engine snapshot. Default signal type/quality and
-- implicit wait fields may be materialised by the engine. Compare the fields
-- used by ScheduleBuilder before taking possession of the normalized row.
local function accepted(row, request)
	if not row or not row.temporary or row.created_by_interrupt or row.station ~= request.station
		or row.rail ~= request.rail or (row.rail and (not row.rail.valid or row.rail_direction ~= request.rail_direction)) then return false end
	local waits, wanted = row.wait_conditions or {}, request.wait_conditions or {}
	if #waits ~= #wanted then return false end
	for i, expected in ipairs(wanted) do
		local wait = waits[i]
		if wait.type ~= expected.type or (expected.ticks and wait.ticks ~= expected.ticks)
			or (i > 1 and expected.compare_type and wait.compare_type ~= expected.compare_type) then return false end
		local condition = expected.condition
		if condition then
			local actual = wait.condition
			if not actual or actual.comparator ~= condition.comparator or actual.second_signal
				or (actual.constant or 0) ~= (condition.constant or 0) then return false end
			local a, b = actual.first_signal, condition.first_signal
			if not a or not b or a.name ~= b.name or (a.type or 'item') ~= (b.type or 'item')
				or (a.quality or 'normal') ~= (b.quality or 'normal') then return false end
		end
	end
	return true
end

-- Keep an in-memory view only for the duration of a synchronous write. No
-- callbacks receive these tables. Never compensate an edit on a new owner.
local function begin(entity, schedule, refuel, lift, depot)
	if not (entity.valid and not entity.manual_mode and schedule.valid and depot.valid) then return end
	local rows = schedule.get_records() or {}
	local first, obsolete, base = 1, {}, false
	for i, row in ipairs(rows) do
		if row.created_by_interrupt then
			if not refuel or i ~= first then return end
			first = first + 1
		elseif not row.temporary then
			if row.station then base = true end
		elseif not refuel or lift then
			if not orders.points_at(row, depot) and not (lift and ElevatorTravel.is_elevator_order(row)) then return end
			obsolete[#obsolete + 1] = i
		end
	end
	if not base then return end
	return {entity = entity, schedule = schedule, group = entity.group, rows = rows,
		first = first, current = schedule.current, obsolete = obsolete, added = 0}
end

local function active(tx)
	return tx.entity.valid and tx.schedule.valid and not tx.entity.manual_mode and tx.entity.group == tx.group
		and (not tx.owns or tx.owns())
end

local function intact(tx)
	return active(tx) and orders.same_rows(tx.schedule, tx.rows)
end

-- Roll back only our own accepted prefix, never an interrupt or a stop that
-- another handler has since repurposed. The old return leg still exists here.
local function withdraw(tx)
	if not intact(tx) then return end
	for n = tx.added, 1, -1 do
		local i = tx.first + n - 1
		tx.schedule.remove_record({schedule_index = i})
		table.remove(tx.rows, i)
		if not intact(tx) then return end
	end
	if tx.current and tx.current >= tx.first and tx.rows[tx.current] and tx.schedule.current ~= tx.current then
		tx.schedule.go_to_station(tx.current)
	end
end

local function insert(tx, records)
	if #records == 0 then return false end
	for n, request in ipairs(records) do
		local i = tx.first + n - 1
		if request.rail and not request.rail.valid then withdraw(tx); return false end
		local input = {}
		for k, value in pairs(request) do input[k] = value end
		input.index = {schedule_index = i}
		local added = tx.schedule.add_record(input)
		if not active(tx) then return false end
		if added ~= i or tx.schedule.get_record_count() ~= #tx.rows + 1 then withdraw(tx); return false end
		local row = tx.schedule.get_record(input.index)
		if not accepted(row, request) then return false end
		table.insert(tx.rows, i, row)
		tx.added = n
		-- A same-length rewrite of an earlier row is a takeover too. Do not
		-- submit even one further record to that route.
		if not intact(tx) then return false end
	end
	return true
end

-- Temporary diagnostic, depot recovery and nonempty-train orders use the
-- same admission rule without declaring the old return leg obsolete.
function orders.insert_temporary(entity, schedule, first, records, owns)
	if not (entity.valid and schedule.valid) then return false end
	local tx = {entity=entity, schedule=schedule, group=entity.group, rows=schedule.get_records() or {},
		first=first, current=schedule.current, added=0, owns=owns}
	return active(tx) and insert(tx, records)
end

-- Remove only the obsolete return entries identified before insertion. After
-- the first deletion we no longer own a complete rollback route.
local function retire_return(tx)
	for j = #tx.obsolete, 1, -1 do
		local i = tx.obsolete[j] + tx.added
		local at = {schedule_index = i}
		if not active(tx) or not orders.same_record(tx.schedule.get_record(at), tx.rows[i]) then return false end
		tx.schedule.remove_record(at)
		table.remove(tx.rows, i)
		if not intact(tx) then return false end
	end
	return true
end

function orders.refuel(data, records, depot_stop, owns)
	local tx = begin(data.t_entity, data.t_schedule, true, not data.all_same_surface, depot_stop)
	if not tx then return false end
	tx.owns = owns
	if not active(tx) or not insert(tx, records) or not retire_return(tx) then return false end
	-- Do not skip the active interrupt prefix to force a fuel visit.
	if tx.schedule.current >= tx.first then tx.schedule.go_to_station(tx.first) end
	return intact(tx)
end

function orders.install(train, depot_stop, records, at_depot, cross_surface, owns)
	local entity = train.entity
	if not entity.valid then return false, DIAG_DISPATCH_TRAIN_INVALID end
	local tx = begin(entity, entity.get_schedule(), false, cross_surface, depot_stop)
	if not tx then return false, DIAG_DISPATCH_SCHEDULE_REJECTED end
	tx.owns = owns
	if not active(tx) then return false, DIAG_DISPATCH_SCHEDULE_REJECTED end
	if at_depot then
		local origin = tx.rows[tx.current]
		if not origin or origin.temporary or origin.station ~= depot_stop.backer_name then
			return false, DIAG_DISPATCH_SCHEDULE_REJECTED
		end
	end
	if not insert(tx, records) then
		return false, entity.valid and DIAG_DISPATCH_SCHEDULE_REJECTED or DIAG_DISPATCH_TRAIN_INVALID
	end
	if at_depot then
		-- Complete the actual inactivity order, not an arbitrary last stop.
		tx.schedule.go_to_station(tx.current + tx.added)
	elseif tx.schedule.current ~= 1 then
		tx.schedule.go_to_station(1)
	end
	if not entity.valid then return false, DIAG_DISPATCH_TRAIN_INVALID end
	if not intact(tx) then return false, DIAG_DISPATCH_SCHEDULE_REJECTED end
	if not entity.has_path and not (at_depot and entity.state == defines.train_state.wait_station
		and entity.station == depot_stop) then
		withdraw(tx)
		return false, DIAG_DISPATCH_NO_PATH_AFTER_WRITE
	end
	if not retire_return(tx) then return false, DIAG_DISPATCH_SCHEDULE_REJECTED end
	return true
end

return orders
