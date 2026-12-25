--By Mami
local get_distance = require("__flib__.position").distance
local diag = require("scripts.diag")
local orders = require("scripts.delivery-orders")
local bit_extract = bit32.extract
local bit_replace = bit32.replace

local DEFINES_WORKING = defines.entity_status.working
local DEFINES_LOW_POWER = defines.entity_status.low_power
--local DEFINES_COMBINATOR_INPUT = defines.circuit_connector_id.combinator_input

--Stack sizes never change at runtime, and prototypes.item lookups are hot enough in
--the dispatch loop to be worth paying for once at load.
local stack_size_cache = {}

for name, prototype in pairs(prototypes.item) do
	stack_size_cache[name] = prototype.stack_size
end

---@param map_data MapData
---@param item_name string
function get_stack_size(map_data, item_name)
	return stack_size_cache[item_name]
end

---NOTE: does not check .valid
---@param entity0 LuaEntity
---@param entity1 LuaEntity
function get_dist(entity0, entity1)
	local surface0 = entity0.surface_index
	local surface1 = entity1.surface_index
	return (surface0 == surface1 and get_distance(entity0.position, entity1.position) or DIFFERENT_SURFACE_DISTANCE)
end

---Get a rolling stock entity associated to the train. Attempts to get
---the front stock if possible.
---@param train LuaTrain
---@return LuaEntity?
function get_any_train_entity(train)
	return train and train.valid and (train.front_stock or train.back_stock or train.carriages[1]) or nil
end

---@param e Station|Refueler|Train|StopInfo
---@param network_name string
---@return int
function get_network_mask(e, network_name)
	if e.network_name == NETWORK_EACH then
		return type(e.network_mask) == "table" and e.network_mask[network_name] or 0
	end
	return e.network_name == network_name and e.network_mask or 0
end

--- Sets colors of all locomotives of the train to the color of the given station.
--- Respects the copy_color_from_train_stop user setting.
---@param train LuaTrain
---@param station LuaEntity
function color_train_by_stop(train, station)
	for _, locomotive in ipairs(train.locomotives.front_movers) do
		if locomotive.copy_color_from_train_stop then
			locomotive.color = station.color
		end
	end
	for _, locomotive in ipairs(train.locomotives.back_movers) do
		if locomotive.copy_color_from_train_stop then
			locomotive.color = station.color
		end
	end
end

------------------------------------------------------------------------------
--[[train schedules]] --
------------------------------------------------------------------------------

---@type WaitCondition
local condition_wait_inactive = { type = "inactivity", compare_type = "and", ticks = INACTIVITY_TIME }
---@type WaitCondition
local condition_empty = { type = "empty", compare_type = "and" }
---@type WaitCondition
local condition_circuit = {
	type = "circuit",
	compare_type = "and",
	condition = {
		comparator = ">",
		first_signal = { type = "virtual", name = "signal-check" },
		constant = 0,
	},
}
---@type WaitCondition[]
local conditions_only_inactive = { condition_wait_inactive }
---@type WaitCondition[]
local conditions_direct_to_station = { { type = "time", compare_type = "and", ticks = 1 } }

---@param id_item string
---@param id integer
local function stop_id_condition(id_item, id)
	return {
		type = "fuel_item_count_any",
		compare_type = "and",
		condition = {
			comparator = "≤",
			first_signal = { type = "item", name = id_item, quality = "normal" },
			constant = id,
		}
	}
end

local ID_ITEM_TO_STATUS = {
    [PROVIDER_ID_ITEM] = STATUS_P,
    [REQUESTER_ID_ITEM] = STATUS_R,
    [REFUELER_ID_ITEM] = STATUS_F,
}

-- A stop id is a synthetic wait condition, not necessarily the first condition after a user edit.
local function stop_marker(record)
	if not record.temporary or record.created_by_interrupt or not record.station then return end
	for _, wait in ipairs(record.wait_conditions or {}) do
		local condition = wait.type == "fuel_item_count_any" and wait.condition
		local signal = condition and condition.first_signal
		local status = signal and ID_ITEM_TO_STATUS[signal.name]
		if status and condition.constant and (condition.comparator == "≤" or condition.comparator == "<=") then
			return status, condition.constant
		end
	end
end

---@class ScheduleSearchResult
---@field schedule_record ScheduleRecord the record of the Cybersyn stop
---@field schedule_index integer the index of the Cybersyn stop in the schedule
---@field stop_type integer STATUS_P | STATUS_R | STATUS_F | STATUS_D
---@field stop_id integer the unit_number of the stop
---@field rail_stop ScheduleRecord? the preceding rail stop if present in the schedule

---@class ScheduleSearchOptions
---@field search_index integer? the schedule index to begin the search at
---@field abort_condition fun(record: ScheduleRecord)? abort the search if a record matches the given condition
---@field stop_id integer? search for the stop with this id
---@field include_depot boolean? should the search consider depots? depots never have a stop_id

---Searches the given schedule records for the next Cybersyn stop.
---Assumes the stops have been created with a stop_id_condition().
---@param schedule_records ScheduleRecord[] the schedule to search in
---@param options ScheduleSearchOptions
---@return ScheduleSearchResult? result nil if no matching Cybersyn stop is in the schedule
function find_next_cybersyn_stop(schedule_records, options)
	for i = options.search_index or 1, #schedule_records do
		local record = schedule_records[i]
		if options.abort_condition and options.abort_condition(record) then	return end

		local stop_type, id = stop_marker(record)
		if stop_type and (not options.stop_id or options.stop_id == id) then
			local prev = schedule_records[i - 1]
			return {
				schedule_record = record, schedule_index = i, stop_type = stop_type, stop_id = id,
				rail_stop = prev and not prev.created_by_interrupt and prev.rail and prev or nil,
			}
		elseif options.include_depot and not record.temporary and not record.created_by_interrupt and record.station then
			---@type ScheduleSearchResult
			return {
				schedule_record = record,
				schedule_index = i,
				stop_type = STATUS_D,
				stop_id = 0,
				rail_stop = i > 1 and schedule_records[i-1].rail and schedule_records[i-1] or nil,
			}
		end
	end
end

---@param stop LuaEntity
---@param manifest Manifest
---@param schedule_settings Cybersyn.StationScheduleSettings
---@param include_id boolean? will add a condition that has the unit_number of the stop as a constant
---@return AddRecordData
function create_loading_order(stop, manifest, schedule_settings, include_id)
	---@type WaitCondition[]
	local conditions = {}

	if include_id then
		conditions[#conditions + 1] = stop_id_condition(PROVIDER_ID_ITEM, stop.unit_number)
	end

	for _, item in ipairs(manifest) do
		local cond_type
		if item.type == "fluid" then
			cond_type = "fluid_count"
		else
			cond_type = "item_count"
		end

		if not (schedule_settings.disable_manifest_condition and
			-- one other wait condition is required without manifest loading conditions
			(schedule_settings.enable_inactive or
			schedule_settings.enable_circuit_condition))
		then
			conditions[#conditions + 1] = {
				type = cond_type,
				compare_type = "and",
				condition = {
					comparator = "≥",
					first_signal = { type = item.type, name = item.name, quality = item.quality },
					constant = item.count,
				},
			}
		end
	end
	if schedule_settings.enable_inactive then
		conditions[#conditions + 1] = condition_wait_inactive
	end
	if schedule_settings.enable_circuit_condition then
		conditions[#conditions + 1] = condition_circuit
	end
	return {
		station = stop.backer_name,
		wait_conditions = conditions,
		temporary = true, -- avoids modifying a potential train group
	}
end

---@param stop LuaEntity
---@param schedule_settings Cybersyn.StationScheduleSettings
---@param include_id boolean? will add a condition that has the unit_number of the stop as a constant
---@return AddRecordData
function create_unloading_order(stop, schedule_settings, include_id)
	---@type WaitCondition[]
	local conditions = {}

	if include_id then
		conditions[#conditions + 1] = stop_id_condition(REQUESTER_ID_ITEM, stop.unit_number)
	end

	if schedule_settings.enable_inactive then
		conditions[#conditions + 1] = condition_wait_inactive
		if not mod_settings.allow_cargo_in_depot then
			-- This implements the behavior specified in the documentation for
			-- allow_cargo_in_depot. When enabled, trains only wait for inactivity
			-- when unloading at requesters.
			conditions[#conditions + 1] = condition_empty
		end
	else
		-- No inactivity condition = always wait for empty
		conditions[#conditions + 1] = condition_empty
	end

	if schedule_settings.enable_circuit_condition then
		conditions[#conditions + 1] = condition_circuit
	end

	return {
		station = stop.backer_name,
		wait_conditions = conditions,
		temporary = true,
	}
end

---@param depot_name string
---@param id_item string?
---@param id integer?
---@return AddRecordData
function create_inactivity_order(depot_name, id_item, id)
	local wait_conditions = id_item and id and {
		stop_id_condition(id_item, id),
		condition_wait_inactive,
	}

	return {
		station = depot_name,
		wait_conditions = wait_conditions or conditions_only_inactive,
		temporary = true,
	}
end

---@param stop LuaEntity
---@return AddRecordData
function create_direct_to_station_order(stop)
	return {
		rail = stop.connected_rail,
		rail_direction = stop.connected_rail_direction,
		wait_conditions = conditions_direct_to_station,
		temporary = true,
	}
end

---@param train LuaTrain
---@param depot_name string
---@param still_parked fun():boolean Optional ownership check for an automatic arrival
function set_depot_schedule(train, depot_name, still_parked)
	if not train.valid or (still_parked and not still_parked()) then return end

	local schedule, group, manual = train.get_schedule(), train.group, train.manual_mode
	local records = schedule.get_records() or {}
	local original_count = #records
	local function still_ours()
		return train.valid and schedule.valid and train.group == group and train.manual_mode == manual
			and (not still_parked or still_parked()) and orders.same_rows(schedule, records)
	end
	-- Take over the base order as before, but never turn a temporary visit into the group's base
	-- or delete interrupt records that the engine is still executing.
	local keep, retained
	for i = #records, 1, -1 do
		local record = records[i]
		if not record.created_by_interrupt and not record.temporary and record.station == depot_name
			and record.wait_conditions and #record.wait_conditions == 1 and record.wait_conditions[1].type == "inactivity" then
			keep, retained = i, record
			break
		end
	end

	-- Add the replacement before deleting the old base. An empty schedule can
	-- take the train out of its depot while the callback is still executing.
	if not keep then
		local depot_record = {
			station = depot_name,
			wait_conditions = conditions_only_inactive,
			-- the only schedule entry that is not temporary
		}
		local added = schedule.add_record(depot_record)
		if added ~= original_count + 1 or not train.valid or not schedule.valid then return end
		local row = schedule.get_record({schedule_index = added})
		local waits = row and row.wait_conditions
		if not waits or #waits ~= 1 or waits[1].type ~= "inactivity" or waits[1].ticks ~= INACTIVITY_TIME
			or row.temporary or row.created_by_interrupt or row.station ~= depot_name then return end
		records[added] = row
		if not still_ours() then return end
		if train.group and train.group ~= "" then
			game.print({ "cybersyn-messages.control-train-group", train.group, depot_name })
		end
	end
	for i = original_count, 1, -1 do
		local before = records[i]
		if i ~= keep and not before.created_by_interrupt then
			local index = { schedule_index = i }
			local current = schedule.get_record(index)
			if not orders.same_record(current, before) then return end
			schedule.remove_record(index)
			table.remove(records, i)
			if not still_ours() then return end
		end
	end
	-- A callback can have edited the one retained row without changing its
	-- index or the schedule length. Do not announce a depot on a different route.
	local base
	for _, row in ipairs(schedule.get_records() or {}) do
		if not row.created_by_interrupt then
			if base or row.temporary or row.station ~= depot_name then return end
			base = row
		end
	end
	if not base then return end
	if keep then return orders.same_record(base, retained) end
	local waits = base.wait_conditions
	return waits and #waits == 1 and waits[1].type == "inactivity" and waits[1].ticks == INACTIVITY_TIME
end

---@param train LuaTrain
function lock_train(train)
	if train.valid then
		train.manual_mode = true
	end
end
---@param train LuaTrain
---@param depot_name string
function lock_train_to_depot(train, depot_name, owns)
	if not train.valid or (owns and not owns()) then return end

	local schedule = train.get_schedule()
	if schedule.get_record_count() == 0 then
		train.manual_mode = true
		return
	end

	local current = schedule.current
	local record = {
		station = depot_name,
		wait_conditions = { { type = "inactivity", compare_type = "and", ticks = LOCK_TRAIN_TIME } },
		temporary = true,
	}
	if not orders.insert_temporary(train, schedule, current, {record}, owns) then return end
	if schedule.current == current or schedule.current == current + 1 then schedule.go_to_station(current) end
end

---@param train LuaTrain
---@param stop LuaEntity
---@param old_name string
function rename_manifest_schedule(train, stop, old_name)
	if not (train and train.valid and stop and stop.valid) or stop.backer_name == old_name then return end
	local schedule = train.get_schedule()
	local records = schedule.get_records() or {}
	for i, record in ipairs(records) do
		if record.temporary and not record.created_by_interrupt and record.station == old_name then
			local _, id = stop_marker(record)
			if id == stop.unit_number or (not id and orders.points_at(records[i - 1], stop)) then
				local is_current, name = schedule.current == i, stop.backer_name
				local train_id, group, manual = train.id, train.group, train.manual_mode
				local owner = storage.trains[train_id]
				local manifest, fuel = owner and owner.manifest, owner and owner.refueler_id
				local function retained()
					return train.valid and train.id == train_id and schedule.valid and train.group == group
						and train.manual_mode == manual and stop.valid and stop.backer_name == name
						and storage.trains[train_id] == owner and (not owner or (owner.entity == train
							and not owner.removing and not owner.se_is_being_teleported
							and owner.manifest == manifest and owner.refueler_id == fuel))
						and (id or orders.points_at(records[i - 1], stop)) and orders.same_rows(schedule, records)
				end
				-- The old row and its waits must still be ours after the insert.
				-- A listener can replace it with a different visit to the same station.
				local replacement = {}
				for k, value in pairs(record) do replacement[k] = value end
				replacement.station, replacement.index = name, {schedule_index = i}
				if not retained() or schedule.add_record(replacement) ~= i then return end
				table.insert(records, i, replacement)
				if not retained() or (is_current and schedule.current ~= i and schedule.current ~= i + 1) then return end
				schedule.remove_record({schedule_index = i + 1})
				table.remove(records, i + 1)
				if is_current and not manual and retained() and schedule.current == i + 1 then schedule.go_to_station(i) end
				return
			end
		end
	end
end

---@class ScheduleBuilder : Class
---@field public records AddRecordData[]
---@field public stops (LuaEntity?)[]
---@field private i integer
---@field private same_surface boolean
---@field private include_ids boolean
ScheduleBuilder = Class:derive()

---@protected
function ScheduleBuilder:new()
	local instance = self:derive(Class:new())
	instance.records = {}
	instance.stops = {}
	instance.i = 0
	instance.same_surface = true
	instance.include_ids = false
	return instance
end

function ScheduleBuilder:use_ids()
	self.include_ids = true
end

---Adds the given record.
---@param record AddRecordData? nil values are skipped
---@param stop LuaEntity? the stop that's associated with the record, if any
function ScheduleBuilder:add(record, stop)
	if record then
		local i = self.i + 1
		self.records[i] = record
		self.stops[i] = stop
		self.i = i
	end
end

---Adds the given record and prevents further direct_to_stop records.
---@param record AddRecordData? nil values are skipped and dont prevent further direct_to_station records
---@param stop LuaEntity? the stop that's associated with the record, if any
function ScheduleBuilder:add_surface_travel(record, stop)
	if record then
		local i = self.i + 1
		self.records[i] = record
		self.stops[i] = stop
		self.i = i
		self.same_surface = false
		self.include_ids = true
	end
end

---Adds a temporary rail record for the given train stop if there was no previous surface travel.
---@param stop LuaEntity? invalid stops are skipped
function ScheduleBuilder:add_direct_to_stop(stop)
	if self.same_surface and stop and stop.valid then
		local i = self.i + 1
		self.records[i] = create_direct_to_station_order(stop)
		self.stops[i] = stop
		self.i = i
	end
end

---@param p_stop LuaEntity
---@param manifest Manifest
---@param p_schedule_settings Cybersyn.StationScheduleSettings
function ScheduleBuilder:add_loading_order(p_stop, manifest, p_schedule_settings)
	self:add_direct_to_stop(p_stop)
	self:add(create_loading_order(p_stop, manifest, p_schedule_settings, self.include_ids), p_stop)
end

---@param r_stop LuaEntity
---@param r_schedule_settings Cybersyn.StationScheduleSettings
function ScheduleBuilder:add_unloading_order(r_stop, r_schedule_settings)
	self:add_direct_to_stop(r_stop)
	self:add(create_unloading_order(r_stop, r_schedule_settings, self.include_ids), r_stop)
end

---@param f_stop LuaEntity
function ScheduleBuilder:add_refuel_order(f_stop)
	self:add_direct_to_stop(f_stop)
	self:add(create_inactivity_order(f_stop.backer_name, self.include_ids and REFUELER_ID_ITEM or nil, f_stop.unit_number), f_stop)
end

---@param train LuaTrain
---@param probe boolean? on a failure, ask once more ignoring the chain-signal start rule, to name the cause; this
---costs a second pathfinder search, since the engine's result carries no reason for a failure
---@return boolean found
---@return boolean? blocked with probe and not found: a route exists, its start cannot be reserved now. A heuristic:
---the looser search succeeding suggests the chain-signal start is the obstacle, it does not prove it
function ScheduleBuilder:is_path_available(train, probe)
	---@type TrainPathFinderGoal?
	local goal = nil
	for i = 1, self.i do
		if self.stops[i] then
			goal = { train_stop = self.stops[i] }
			break
		end
		local r = self.records[i]
		if r.rail then
			goal = { rail = r.rail, direction = r.rail_direction }
			break
		end
	end
	if not goal then return false end

	local request = {
		type = "any-goal-accessible",
		train = train,
		goals = { goal },
		search_direction = "any-direction-with-locomotives",
		in_chain_signal_section = true,
		shortest_path = true,
	}
	if game.train_manager.request_train_path(request).found_path then return true end
	if not probe then return false end
	request.in_chain_signal_section = false
	return false, game.train_manager.request_train_path(request).found_path
end

---Inserts the given records before the first non-interrupt record in the schedule
---@param schedule LuaSchedule
---@param records AddRecordData[] supports optional entries by skipping falsy ones
---@return int insert_index the index of the first inserted record
---@return int insert_count the number of records that were truthy and thus inserted
function add_records_after_interrupt(schedule, records, entity, owns)
	local last_interrupt = 0
	for i = 1, schedule.get_record_count() do
		-- read single records to optimize under the assumption there is no interrupt
		-- (tick_dispatch won't schedule deliveries if there is one)
		local record = schedule.get_record({ schedule_index = i }) --[[@as ScheduleRecord]]
		if not record.created_by_interrupt then break end
		last_interrupt = i
	end

	local first, selected = last_interrupt + 1, {}
	for _, record in ipairs(records) do
		if record then selected[#selected + 1] = record end
	end
	local accepted = orders.insert_temporary(entity, schedule, first, selected, owns)
	return first, accepted and #selected or 0
end

---NOTE: does not check .valid
---@param map_data MapData
---@param train Train
---@param depot_stop LuaEntity
---@param same_depot boolean
---@param p_stop LuaEntity
---@param p_schedule_settings Cybersyn.StationScheduleSettings
---@param r_stop LuaEntity
---@param r_schedule_settings Cybersyn.StationScheduleSettings
---@param manifest Manifest
---@param surface_connections Cybersyn.SurfaceConnection[]
---@param start_at_depot boolean?
---@return boolean dispatched
---@return DiagDispatch? why DIAG_DISPATCH_* when not dispatched
function set_manifest_schedule(
		map_data,
		train,
		depot_stop,
		same_depot,
		p_stop,
		p_schedule_settings,
		r_stop,
		r_schedule_settings,
		manifest,
		surface_connections,
		start_at_depot)
	-- A rejected insertion is not a departure, even when the train was parked at its depot.
	local train_e = train.entity
	local schedule = train_e.get_schedule()
	local id = train_e.id
	local tracked = map_data.trains and map_data.trains[id] == train
	local function owns()
		return train_e.valid and train.entity == train_e and depot_stop.valid and p_stop.valid and r_stop.valid
			and (not tracked or (map_data.trains[id] == train and not train.removing and not train.se_is_being_teleported))
	end

	local front = train_e.front_stock
	if not (front and front.valid) then return false, DIAG_DISPATCH_TRAIN_INVALID end
	local origin = front.surface_index
	local all_same_surface = origin == p_stop.surface_index and origin == r_stop.surface_index
		and origin == depot_stop.surface_index

	-- Keep local broken-rail diagnostics. Two named orders alone cannot
	-- carry a train between surfaces or take it back to its depot.
	local function train_stuck(alert)
		if not all_same_surface then
			alert(map_data, train_e)
			return false, DIAG_DISPATCH_NO_PATH
		end
		local _, count = add_records_after_interrupt(schedule, {
			create_loading_order(p_stop, manifest, p_schedule_settings),
			create_unloading_order(r_stop, r_schedule_settings),
		}, train_e, owns)
		if count ~= 2 or not owns() then return false, DIAG_DISPATCH_SCHEDULE_REJECTED end
		lock_train(train_e)
		if not owns() then return false, DIAG_DISPATCH_TRAIN_INVALID end
		alert(map_data, train_e)
		return true
	end

	if not p_stop.connected_rail or not r_stop.connected_rail then
		return train_stuck(send_alert_station_of_train_broken)
	end
	if same_depot and not depot_stop.connected_rail then
		return train_stuck(send_alert_depot_of_train_broken)
	end

	local new_schedule = nil

	if all_same_surface then
		new_schedule = ScheduleBuilder:new()
		new_schedule:add_loading_order(p_stop, manifest, p_schedule_settings)
		new_schedule:add_unloading_order(r_stop, r_schedule_settings)
		if same_depot then
			new_schedule:add_direct_to_stop(depot_stop)
		end
	else
		if IS_SE_PRESENT and surface_connections then
			new_schedule = ElevatorTravel.se_set_manifest_schedule(
				train_e,
				depot_stop,
				same_depot,
				p_stop,
				p_schedule_settings,
				r_stop,
				r_schedule_settings,
				manifest,
				surface_connections,
				start_at_depot
			)
		end

		-- if not records and OTHER_TRAVEL_METHOD then ...
	end

	if new_schedule and next(new_schedule.records) then
		-- only available trains that are mid-travel can run into a situation where the train will have no path
		if train.status == STATUS_TO_D_BYPASS then
			local found, blocked = new_schedule:is_path_available(train_e, map_data.diag and map_data.diag.full)
			if not found then
				-- give the train some time to travel and avoid expensive path checks for a while
				train.skip_path_checks_until = game.tick + NO_PATH_SKIP_TIME
				return false, blocked and DIAG_DISPATCH_PATH_BLOCKED or DIAG_DISPATCH_NO_PATH
			end
		end
		return orders.install(train, depot_stop, new_schedule.records, start_at_depot, not all_same_surface, owns)
	end

	if not all_same_surface then send_alert_cannot_path_between_surfaces(map_data, train_e) end
	return false, DIAG_DISPATCH_NO_PATH
end

---@class RefuelSchedulingData
---@field train Train
---@field t_id uint
---@field t_surface uint
---@field t_entity LuaTrain
---@field t_stock LuaEntity
---@field t_schedule LuaSchedule
---@field refueler Refueler
---@field f_id uint
---@field f_surface uint
---@field f_stop LuaEntity
---@field all_same_surface boolean
---@field surface_connections Cybersyn.SurfaceConnection[]

---NOTE: does not check .valid
---@param map_data MapData
---@param data RefuelSchedulingData
function add_refueler_schedule(map_data, data)
	local stop = data.f_stop
	if not stop.connected_rail then
		send_alert_refueler_of_train_broken(map_data, data.t_entity)
		return false
	end

	local depot = map_data.depots[data.train.depot_id]
	if not (depot and depot.entity_stop.valid) then return false end
	local new_schedule = nil

	if data.all_same_surface then
		new_schedule = ScheduleBuilder:new()
		new_schedule:add_refuel_order(stop)
		-- no need to deal with direct-to-depot, must already be present and won't be removed
	else
		if IS_SE_PRESENT then
			new_schedule = ElevatorTravel.se_add_refueler_schedule(map_data, data)
		end

		-- if not records and OTHER_TRAVEL_METHOD then ...
	end

	if new_schedule and next(new_schedule.records) then
		local function owns()
			return data.t_entity.valid and map_data.trains[data.t_id] == data.train and data.train.entity == data.t_entity
				and not data.train.removing and not data.train.se_is_being_teleported and not data.train.manifest
				and not data.train.refueler_id and data.train.status == STATUS_R
		end
		if orders.refuel(data, new_schedule.records, depot.entity_stop, owns) then return true end
		if owns() then
			lock_train(data.t_entity)
			if data.t_entity.valid then send_alert_refueler_of_train_broken(map_data, data.t_entity) end
		end
		return false
	end

	-- A named stop on another surface is not a route. Leave the return leg intact.
	send_alert_cannot_path_between_surfaces(map_data, data.t_entity)
	return false
end

------------------------------------------------------------------------------
--[[combinators]] --
------------------------------------------------------------------------------

---@param comb LuaEntity
function get_comb_control(comb)
	--NOTE: using this as opposed to get_comb_params gives you R/W access
	return comb.get_or_create_control_behavior() --[[@as LuaArithmeticCombinatorControlBehavior]]
end
---@param comb LuaEntity
function get_comb_params(comb)
	return comb.get_or_create_control_behavior().parameters --[[@as ArithmeticCombinatorParameters]]
end

---NOTE: does not check .valid
---@param station Station
function set_station_from_comb(station)
	--NOTE: this does nothing to update currently active deliveries
	--NOTE: this can only be called at the tick init boundary

	-- Extract settings from station combinator
	local params = get_comb_params(station.entity_comb1)
	local signal = params.first_signal

	local bits = params.second_constant or 0
	local is_pr_state = bit_extract(bits, 0, 2)
	local allows_all_trains = bit_extract(bits, SETTING_DISABLE_ALLOW_LIST) > 0
	local is_stack = bit_extract(bits, SETTING_IS_STACK) > 0
	local enable_inactive = bit_extract(bits, SETTING_ENABLE_INACTIVE) > 0
	local enable_circuit_condition = bit_extract(bits, SETTING_ENABLE_CIRCUIT_CONDITION) > 0
	local disable_manifest_condition = bit_extract(bits, SETTING_DISABLE_MANIFEST_CONDITION) > 0

	station.allows_all_trains = allows_all_trains
	station.is_stack = is_stack
	station.enable_inactive = enable_inactive
	station.is_p = (is_pr_state == 0 or is_pr_state == 1) or nil
	station.is_r = (is_pr_state == 0 or is_pr_state == 2) or nil
	station.enable_circuit_condition = enable_circuit_condition
	station.disable_manifest_condition = disable_manifest_condition

	-- Extract settings from station control combinator, if it exists
	local enable_train_count = nil
	local enable_manual_inventory = nil

	if station.entity_comb2 and station.entity_comb2.valid then
		local params2 = get_comb_params(station.entity_comb2)
		local bits2 = params2.second_constant or 0
		enable_train_count = bit_extract(bits2, SETTING_ENABLE_TRAIN_COUNT) > 0
		enable_manual_inventory = bit_extract(bits2, SETTING_ENABLE_MANUAL_INVENTORY) > 0
	end

	station.enable_train_count = enable_train_count
	station.enable_manual_inventory = enable_manual_inventory

	local new_name = signal and signal.name or nil
	if station.network_name ~= new_name then
		station.network_name = new_name
		if station.network_name == NETWORK_EACH then
			station.network_mask = {}
		else
			station.network_mask = 0
		end
	end
end
---NOTE: does not check .valid
---@param mod_settings CybersynModSettings
---@param train Train
---@param comb LuaEntity
function set_train_from_comb(mod_settings, train, comb)
	--NOTE: this does nothing to update currently active deliveries
	local params = get_comb_params(comb)
	local signal = params.first_signal
	local network_name = signal and signal.name or nil

	local bits = params.second_constant or 0
	local disable_bypass = bit_extract(bits, SETTING_DISABLE_DEPOT_BYPASS) > 0
	local use_any_depot = bit_extract(bits, SETTING_USE_ANY_DEPOT) > 0

	train.network_name = network_name
	train.disable_bypass = disable_bypass
	train.use_any_depot = use_any_depot

	local is_each = train.network_name == NETWORK_EACH
	if is_each then
		train.network_mask = {}
	else
		train.network_mask = mod_settings.network_mask
	end
	train.priority = mod_settings.priority
	local signals = comb.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
	if signals then
		for k, v in pairs(signals) do
			local item_name = v.signal.name
			local item_type = v.signal.type or "item"
			local item_count = v.count
			if item_name then
				if item_type == "virtual" then
					if item_name == SIGNAL_PRIORITY then
						train.priority = item_count
					elseif is_each then
						if item_name ~= REQUEST_THRESHOLD and item_name ~= REQUEST_FLUID_THRESHOLD and  item_name ~= LOCKED_SLOTS then
							train.network_mask[item_name] = item_count
						end
					end
				end
				if item_name == network_name then
					train.network_mask = item_count
				end
			end
		end
	end
end
--- A refueler combinator's network, mask and priority as its parameters and circuit signals say now.
---@param comb LuaEntity
---@param params ArithmeticCombinatorParameters get_comb_params(comb)
---@param mod_settings CybersynModSettings
---@return string? network_name
---@return int|{[string]: int} network_mask
---@return int priority
function read_refueler_network(comb, params, mod_settings)
	local signal = params.first_signal
	local network_name = signal and signal.name or nil
	local is_each = network_name == NETWORK_EACH
	local network_mask = is_each and {} or mod_settings.network_mask
	local priority = mod_settings.priority

	local signals = comb.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
	if signals then
		for k, v in pairs(signals) do
			local item_name = v.signal.name
			local item_type = v.signal.type or "item"
			local item_count = v.count
			if item_name then
				if item_type == "virtual" then
					if item_name == SIGNAL_PRIORITY then
						priority = item_count
					elseif is_each then
						if item_name ~= REQUEST_THRESHOLD and item_name ~= REQUEST_FLUID_THRESHOLD and  item_name ~= LOCKED_SLOTS then
							network_mask[item_name] = item_count
						end
					end
				end
				if item_name == network_name then
					network_mask = item_count
				end
			end
		end
	end
	return network_name, network_mask, priority
end

---@param map_data MapData
---@param mod_settings CybersynModSettings
---@param id uint
---@param refueler Refueler
function set_refueler_from_comb(map_data, mod_settings, id, refueler)
	--NOTE: this does nothing to update currently active deliveries
	local params = get_comb_params(refueler.entity_comb)
	local bits = params.second_constant or 0
	local old_network = refueler.network_name
	local old_network_mask = refueler.network_mask

	refueler.network_name, refueler.network_mask, refueler.priority =
		read_refueler_network(refueler.entity_comb, params, mod_settings)
	refueler.allows_all_trains = bit_extract(bits, SETTING_DISABLE_ALLOW_LIST) > 0
	map_data.each_refuelers[id] = refueler.network_name == NETWORK_EACH or nil

	local f, a
	if old_network == NETWORK_EACH then
		f, a = pairs(old_network_mask --[[@as {[string]: int}]])
	elseif old_network ~= refueler.network_name then
		f, a = once, old_network
	else
		f, a = once, nil
	end
	for network_name, _ in f, a do
		local network = map_data.to_refuelers[network_name]
		if network then
			network[id] = nil
			if next(network) == nil then
				map_data.to_refuelers[network_name] = nil
			end
		end
	end

	if refueler.network_name == NETWORK_EACH then
		f, a = pairs(refueler.network_mask --[[@as {[string]: int}]])
	elseif old_network ~= refueler.network_name then
		f, a = once, refueler.network_name
	else
		f, a = once, nil
	end
	for network_name, _ in f, a do
		local network = map_data.to_refuelers[network_name]
		if not network then
			network = {}
			map_data.to_refuelers[network_name] = network
		end
		network[id] = true
	end
end

---@param map_data MapData
---@param station Station
function update_display(map_data, station)
	local comb = station.entity_comb1
	if comb.valid then
		local control = get_comb_control(comb)
		local params = control.parameters
		--NOTE: the following check can cause a bug where the display desyncs if the player changes the operation of the combinator and then changes it back before the mod can notice, however removing it causes a bug where the user's change is overwritten and ignored. Everything's bad we need an event to catch copy-paste by blueprint.
		if is_station_op(params.operation) then
			local old_operation = params.operation
			if station.display_state == 0 then
				params.operation = MODE_PRIMARY_IO
			elseif station.display_state % 2 == 1 then
				params.operation = MODE_PRIMARY_IO_ACTIVE
			else
				params.operation = MODE_PRIMARY_IO_FAILED_REQUEST
			end
			if params.operation ~= old_operation then
				control.parameters = params
			end
		end
	end
end

--- Shows an inventory combinator's red I while its own request goes unserved (`station.inv_failed`), else the cyan I.
--- A combinator showing another mode is left alone, as `update_display` leaves a station combinator alone.
---@param map_data MapData
---@param station Station
---@param unit uint
function update_inv_display(map_data, station, unit)
	local comb = station.secondary_inv_combs[unit]
	if comb and comb.valid then
		local control = get_comb_control(comb)
		local params = control.parameters
		if is_secondary_inventory_op(params.operation) then
			local failed = station.inv_failed
			local op = failed and failed[unit] and MODE_SECONDARY_INVENTORY_FAILED or MODE_SECONDARY_INVENTORY
			if params.operation ~= op then
				params.operation = op
				control.parameters = params
			end
		end
	end
end

--- The mode is the combinator's operation with the display variants of the primary and the secondary inventory
--- folded into their mode.
---@param comb LuaEntity
function get_comb_gui_settings(comb)
	local params = get_comb_params(comb)
	local op = params.operation

	local switch_state = "none"
	local bits = params.second_constant or 0
	local is_pr_state = bit_extract(bits, 0, 2)
	if is_pr_state == 0 then
		switch_state = "none"
	elseif is_pr_state == 1 then
		switch_state = "left"
	elseif is_pr_state == 2 then
		switch_state = "right"
	end

	local mode = op
	if op == MODE_PRIMARY_IO_ACTIVE or op == MODE_PRIMARY_IO_FAILED_REQUEST then
		mode = MODE_PRIMARY_IO
	elseif is_secondary_inventory_op(op) then
		mode = MODE_SECONDARY_INVENTORY
	end
	return mode, params.first_signal, switch_state, bits
end
---@param comb LuaEntity
---@param is_pr_state 0|1|2
function set_comb_is_pr_state(comb, is_pr_state)
	local control = get_comb_control(comb)
	local param = control.parameters
	local bits = param.second_constant or 0

	param.second_constant = bit_replace(bits, is_pr_state, 0, 2)
	control.parameters = param
end
---@param comb LuaEntity
---@param n int
---@param bit boolean
function set_comb_setting(comb, n, bit)
	local control = get_comb_control(comb)
	local param = control.parameters
	local bits = param.second_constant or 0

	param.second_constant = bit_replace(bits, bit and 1 or 0, n)
	control.parameters = param
end
---@param comb LuaEntity
---@param signal SignalID?
function set_comb_network_name(comb, signal)
	local control = get_comb_control(comb)
	local param = control.parameters

	param.first_signal = signal
	control.parameters = param
end
---@param comb LuaEntity
---@param op ArithmeticCombinatorParameterOperation
function set_comb_operation(comb, op)
	local control = get_comb_control(comb)
	local params = control.parameters
	params.operation = op
	control.parameters = params
end

--- Set the output signals of a Cybersyn combinator.
---@param map_data MapData Cybersyn stored data.
---@param comb LuaEntity Factorio combinator entity.
---@param signals LogisticFilter[]?
function set_combinator_output(map_data, comb, signals)
	local out = map_data.to_output[comb.unit_number]
	if out and out.valid then
		-- out is a non-interactable, invisible combinator which means players cannot change the number of sections
		out.get_or_create_control_behavior().get_section(1).filters = signals or {}
	end
end

---@param station Station
---@return Signal[]? comb1_signals
---@return Signal[]? comb2_signals
---@return {[uint]: Signal[]}? secondary_inv_signals by combinator unit number; nil when none is working
---@return boolean comb1_working the station combinator is working or on low power (the planner reads it only then)
function get_signals(station)
	local comb1 = station.entity_comb1
	local status1 = comb1.status
	---@type Signal[]?
	local comb1_signals = nil
	---@type Signal[]?
	local comb2_signals = nil
	---@type {[uint]: Signal[]}?
	local secondary_inv_signals = nil

	if status1 ~= DEFINES_WORKING and status1 ~= DEFINES_LOW_POWER then return nil, nil, nil, false end
	comb1_signals = comb1.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)

	local comb2 = station.entity_comb2
	if comb2 then
		local status2 = comb2.valid and comb2.status
		if status2 == DEFINES_WORKING or status2 == DEFINES_LOW_POWER then
			comb2_signals = comb2.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
		end
	end

	-- Read signals from secondary inventory combinators
	for unit_number, sec_comb in pairs(station.secondary_inv_combs) do
		if sec_comb and sec_comb.valid then
			local status = sec_comb.status
			if status == DEFINES_WORKING or status == DEFINES_LOW_POWER then
				local signals = sec_comb.get_signals(defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green)
				if signals then
					secondary_inv_signals = secondary_inv_signals or {}
					secondary_inv_signals[unit_number] = signals
				end
			end
		end
	end

	return comb1_signals, comb2_signals, secondary_inv_signals, true
end

--- Update the station control combinator at the given station if it exists.
---@param map_data MapData
---@param station Station
function set_comb2(map_data, station)
	if station.entity_comb2 and station.entity_comb2.valid then
		local deliveries = station.deliveries
		---@type LogisticFilter[]
		local signals = {}
		for item_hash, count in pairs(deliveries) do
			local item_name, item_quality = unhash_signal(item_hash)
			local item = prototypes.item[item_name]
			-- Delivery accounting can outlive a removed prototype. Do not emit a fictitious fluid.
			if (item or prototypes.fluid[item_name]) and (not item_quality or prototypes.quality[item_quality]) then
				signals[#signals + 1] = {
					value = { type = item and "item" or "fluid", name = item_name,
						quality = item_quality or "normal", comparator = "=" },
					min = count,
				}
			end
		end

		-- Add train count virtual signal if enabled
		if station.enable_train_count then
			local train_count = station.deliveries_total
			if train_count > 0 then
				local i = #signals + 1
				signals[i] = {
					value = "signal-T",
					min = train_count,
				}
			end
		end

		set_combinator_output(map_data, station.entity_comb2, signals)
	end
end

------------------------------------------------------------------------------
--[[alerts]] --
------------------------------------------------------------------------------

---@param entity LuaEntity
local function relay_base_alert(entity, message, sound)
	local sandbox = remote.interfaces["blueprint-sandboxes"]
	if sandbox and sandbox.relay_base_alert then
		remote.call("blueprint-sandboxes", "relay_base_alert", entity.force.index, message,
			entity.surface.index, entity.position, false, sound)
	end
end

---@param train LuaTrain
---@param icon {}
---@param message string
local function send_alert_for_train(train, icon, message, ...)
	local loco = train.front_stock or train.back_stock
	if loco then
		local text = { message, ... }
		loco.force.add_custom_alert(loco, icon, text, true)
		relay_base_alert(loco, text)
	end
end

--- Send an alert about a particular train station.
---@param station LuaEntity Must be a train stop.
---@param icon {}
---@param message string
local function send_alert_for_station(station, icon, message)
	local text = { message }
	station.force.add_custom_alert(station, icon, text, true)
	station.force.play_sound({ path = ALERT_SOUND })
	relay_base_alert(station, text, ALERT_SOUND)
end


local send_alert_about_missing_train_icon = { name = MISSING_TRAIN_NAME, type = "fluid" }
---@param r_stop LuaEntity
---@param p_stop LuaEntity
---@param message string
---@return LocalisedString message as sent, for remove_alert_about_missing_train
function send_alert_about_missing_train(r_stop, p_stop, message)
	local text = { message, r_stop.backer_name, p_stop.backer_name }
	r_stop.force.add_custom_alert(r_stop, send_alert_about_missing_train_icon, text, true)
	relay_base_alert(r_stop, text)
	return text
end

---Removes a requester alert sent by send_alert_about_missing_train, matched by its exact message; without a message,
---every such alert on the stop, leaving other alerts on it alone.
---@param stop LuaEntity
---@param message LocalisedString? as it was sent
function remove_alert_about_missing_train(stop, message, original_force)
	local force = original_force or stop.force
	if not force.valid then return end
	force.remove_alert({ entity = stop, type = defines.alert_type.custom, icon = send_alert_about_missing_train_icon,
		message = message })
end

---@param train LuaTrain
function send_alert_sounds(train)
	local loco = get_any_train_entity(train)
	if loco then
		loco.force.play_sound({ path = ALERT_SOUND })
	end
end

---@param r_stop LuaEntity
---@param p_stop LuaEntity
function send_alert_missing_train(r_stop, p_stop)
	send_alert_about_missing_train(r_stop, p_stop, "cybersyn-messages.missing-train")
	diag.alert(DIAG_ALERT_MISSING_TRAIN, nil, r_stop, p_stop)
end

local send_stuck_train_alert_icon = { name = LOST_TRAIN_NAME, type = "fluid" }
local send_nonempty_train_in_depot_alert_icon = { name = NONEMPTY_TRAIN_NAME, type = "fluid" }
local send_lost_train_alert_icon = { name = LOST_TRAIN_NAME, type = "fluid" }
local TRAIN_ALERT_KEYS = {
	[1] = "stuck-train", [2] = "nonempty-train", [3] = "depot-broken", [4] = "station-broken",
	[5] = "refueler-broken", [6] = "train-at-incorrect", [7] = "cannot-path-between-surfaces",
	[8] = "train-group-schedule-broken", [9] = "train-schedule-broken", [10] = "unexpected-cargo",
}

local function train_alert_text(data)
	local id = data[2]
	if id == 10 and data[4] then
		return { "cybersyn-messages.unexpected-cargo-at", data[4][1], data[4][2] }
	elseif id == 8 then
		local group = data.group
		if not group and data[1].valid then
			local schedule = data[1].get_schedule()
			group = schedule and schedule.group
		end
		if group and group ~= "" then return { "cybersyn-messages.train-group-schedule-broken", group } end
		return { "cybersyn-messages.train-schedule-broken" }
	end
	return { "cybersyn-messages." .. TRAIN_ALERT_KEYS[id] }
end

local function train_alert_icon(data)
	if data[2] == 1 then return send_stuck_train_alert_icon end
	return data[2] == 2 and send_nonempty_train_in_depot_alert_icon or send_lost_train_alert_icon
end

local function remove_train_alert(data)
	local entity = data.entity or (data[1].valid and get_any_train_entity(data[1]))
	if entity and entity.valid then
		local force = data.force or entity.force
		if force.valid then
			force.remove_alert({ entity = entity, type = defines.alert_type.custom,
				icon = train_alert_icon(data), message = data.message or train_alert_text(data) })
		end
	end
end

-- Exact retirement also removes the native marker, not just the bookkeeping row.
local function clear_train_alert(map_data, train_id)
	local alerts = map_data.active_alerts
	local data = alerts and alerts[train_id]
	if not data then return end
	remove_train_alert(data)
	alerts[train_id] = nil
	if next(alerts) == nil then map_data.active_alerts = nil end
end

local function present_train_alert(data)
	local train = data[1]
	local entity = train.front_stock or train.back_stock
	if not entity then return end
	remove_train_alert(data)
	-- A captured/transferred train must not disclose its former force's loading location or group.
	if data.force and data.force ~= entity.force then data[4], data.group = nil, nil end
	data.entity, data.force, data.message = entity, entity.force, train_alert_text(data)
	entity.force.add_custom_alert(entity, train_alert_icon(data), data.message, true)
end

local function set_train_alert(map_data, train, id, context, group)
	local old = map_data.active_alerts and map_data.active_alerts[train.id]
	-- A generic timeout must not overwrite a more specific unresolved finding.
	if id == 1 and old and old[2] ~= 1 then return false end
	if old and old[2] == id and old.group == group
		and ((not old[4] and not context) or (old[4] and context
			and old[4][1] == context[1] and old[4][2] == context[2])) then
		old.last_seen = map_data.total_ticks
		local stock = get_any_train_entity(train)
		if stock and (old.entity ~= stock or old.force ~= stock.force) then present_train_alert(old) end
		return false
	end
	clear_train_alert(map_data, train.id)
	map_data.active_alerts = map_data.active_alerts or {}
	local data = { train, id, map_data.total_ticks, context, group = group }
	map_data.active_alerts[train.id] = data
	present_train_alert(data)
	if id ~= 1 then send_alert_sounds(train) end
	if data.entity then relay_base_alert(data.entity, data.message, id ~= 1 and ALERT_SOUND or nil) end
	return true
end

-- Only notification state changes here. Dispatch, schedules and cargo are untouched.
local function recheck_train_alert(map_data, train_id)
	local data = map_data.active_alerts and map_data.active_alerts[train_id]
	if not data then return end
	local train, id = data[1], data[2]
	local resolved = not train.valid
	if not resolved then
		if id == 1 then
			local record = map_data.trains[train_id]
			resolved = not mod_settings.stuck_train_alert_enabled or not record or not record.manifest
				or record.last_manifest_tick + mod_settings.stuck_train_time * mod_settings.tps >= map_data.total_ticks
		elseif id == 2 or id == 10 then
			-- Moving does not prove that unexpected cargo has been removed.
			resolved = train.get_item_count() == 0 and train.get_fluid_count() == 0
		elseif id == 8 or id == 9 then
			local schedule = train.get_schedule()
			resolved = schedule and orders.has_base(schedule)
		elseif id >= 3 and id <= 7 then
			-- Movement alone does not restore a lost train to Cybersyn. Require acceptance back into
			-- the available fleet, or a later dispatch with a path and no new failure of this kind.
			local record = map_data.trains[train_id]
			resolved = record and not train.manual_mode and ((record.is_available and not record.manifest)
				or (record.manifest and record.last_manifest_tick > (data.last_seen or data[3]) and train.has_path))
		end
	end
	if resolved then clear_train_alert(map_data, train_id) end
end

---@param map_data MapData
---@param train LuaTrain
function send_alert_stuck_train(map_data, train)
	set_train_alert(map_data, train, 1)
	diag.alert(DIAG_ALERT_STUCK, train)
end

---@param map_data MapData
---@param train LuaTrain
function send_alert_nonempty_train_in_depot(map_data, train)
	set_train_alert(map_data, train, 2)
	diag.alert(DIAG_ALERT_NONEMPTY_IN_DEPOT, train)
end

---@param map_data MapData
---@param train LuaTrain
function send_alert_depot_of_train_broken(map_data, train)
	set_train_alert(map_data, train, 3)
	diag.alert(DIAG_ALERT_DEPOT_BROKEN, train)
end
---@param map_data MapData
---@param train LuaTrain
function send_alert_station_of_train_broken(map_data, train)
	set_train_alert(map_data, train, 4)
	diag.alert(DIAG_ALERT_STATION_BROKEN, train)
end
---@param map_data MapData
---@param train LuaTrain
function send_alert_refueler_of_train_broken(map_data, train)
	set_train_alert(map_data, train, 5)
	diag.alert(DIAG_ALERT_REFUELER_BROKEN, train)
end
---@param map_data MapData
---@param train LuaTrain
function send_alert_train_at_incorrect_station(map_data, train)
	set_train_alert(map_data, train, 6)
	diag.alert(DIAG_ALERT_AT_INCORRECT_STATION, train)
end
---@param map_data MapData
---@param train LuaTrain
function send_alert_cannot_path_between_surfaces(map_data, train)
	set_train_alert(map_data, train, 7)
	diag.alert(DIAG_ALERT_CANNOT_PATH_BETWEEN_SURFACES, train)
end
---@param map_data MapData
---@param train LuaTrain
---@param group string
function send_alert_train_group_base_schedule_broken(map_data, train, group)
	set_train_alert(map_data, train, 8, nil, group)
	diag.alert(DIAG_ALERT_GROUP_SCHEDULE_BROKEN, train)
end
---@param map_data MapData
---@param train LuaTrain
function send_alert_train_base_schedule_broken(map_data, train)
	set_train_alert(map_data, train, 9)
	diag.alert(DIAG_ALERT_SCHEDULE_BROKEN, train)
end

--- Alert user when a Cybersyn train arrives at a station with non-default
--- vanilla priority. This usually means a missed delivery.
---@param station LuaEntity Must be a train stop.
function send_alert_station_non_default_priority(station)
	send_alert_for_station(station, send_lost_train_alert_icon, "cybersyn-messages.station-non-default-priority")
	diag.alert(DIAG_ALERT_NON_DEFAULT_PRIORITY, nil, station)
end

---@param train LuaTrain
function send_alert_unexpected_train(train)
	send_alert_for_train(train, send_lost_train_alert_icon, "cybersyn-messages.unexpected-train")
	diag.alert(DIAG_ALERT_UNEXPECTED_TRAIN, train)
end

---@param map_data MapData
---@param train LuaTrain
---@param stop LuaEntity? the stop the train loaded at
function send_alert_unexpected_cargo(map_data, train, stop)
	local context
	if stop and stop.valid then
		local loco = get_any_train_entity(train)
		if loco and loco.force == stop.force then context = { stop.backer_name or "", gps_text(stop) } end
	end
	-- Plain values survive reload and removal of the loading stop; old three-field alerts still work.
	local changed = set_train_alert(map_data, train, 10, context)
	-- Logged by the departure's unexpected_cargo event, which names the item and amount (one row, not two).

	-- Only the owning force, like the alert: other forces must not learn where its stops are.
	if not changed then return end
	if context and stop and stop.valid then
		stop.force.print({ "cybersyn-messages.unexpected-cargo-at", context[1], context[2] } --[[@as LocalisedString]])
	else
		local loco = get_any_train_entity(train)
		if loco then loco.force.print({ "cybersyn-messages.unexpected-cargo" }) end
	end
end

---@param map_data MapData
function process_active_alerts(map_data, train_id)
	if train_id then
		recheck_train_alert(map_data, train_id)
		return
	end
	local alerts = map_data.active_alerts
	if not alerts then return end
	for train_id, data in pairs(alerts) do
		if map_data.active_alerts and map_data.active_alerts[train_id] == data then
			recheck_train_alert(map_data, train_id)
			if map_data.active_alerts and map_data.active_alerts[train_id] == data then
				present_train_alert(data)
			elseif data[2] == 2 and data[1].valid then
				-- Keep the existing empty-depot retry; removing a marker must not change dispatch.
				on_train_changed({ train = data[1] })
			end
		end
	end
end
