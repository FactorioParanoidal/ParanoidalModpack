-- Code related to Space Exploration compatibility.
local orders = require("scripts.delivery-orders")

local SE_ELEVATOR_ORBIT_SUFFIX = " ↓"
local SE_ELEVATOR_PLANET_SUFFIX = " ↑"
local SE_ELEVATOR_SUFFIX_LENGTH = #SE_ELEVATOR_ORBIT_SUFFIX
local SE_ELEVATOR_PREFIX = "[img=entity/se-space-elevator]  "
local SE_ELEVATOR_PREFIX_LENGTH = #SE_ELEVATOR_PREFIX

local string_sub = string.sub

---Can be used as a predicate with find_next_cybersyn_stop
---@param record ScheduleRecord|AddRecordData
---@return string? elevator_stop_name
---@return boolean? is_ground_to_orbit
local function se_is_elevator_schedule_record(record)
	local name = record.station
	if not name then return end

	local prefix = string_sub(name, 1, SE_ELEVATOR_PREFIX_LENGTH)
	if prefix == SE_ELEVATOR_PREFIX then
		local suffix = string_sub(name, -SE_ELEVATOR_SUFFIX_LENGTH)
		if suffix == SE_ELEVATOR_ORBIT_SUFFIX then
			return name, false
		elseif suffix == SE_ELEVATOR_PLANET_SUFFIX then
			return name, true
		end
	end
end

ElevatorTravel = { is_elevator_order = se_is_elevator_schedule_record }

---@param map_data MapData
---@param train Train
---@param schedule LuaSchedule
---@param found_cybersyn_stop ScheduleSearchResult
---@param schedule_offset integer keeps track of modifications to the actual schedule since found_cybersyn_stop was determined
---@param owns fun():boolean
---@return integer? updated_schedule_offset nil if the route changed during insertion
local function se_add_direct_to_station_order(map_data, train, schedule, found_cybersyn_stop, schedule_offset, owns)
	if found_cybersyn_stop.rail_stop then
		return schedule_offset -- already has a rail stop
	end

	---@param station Station|Refueler|Depot|nil
	---@param send_alert fun(map_data: MapData, train: LuaTrain)
	---@return Station|Refueler|Depot|nil
	local function validate(station, send_alert)
		local stop = station and station.entity_stop
		if stop and stop.valid and stop.connected_rail then
			return station
		end

		-- This will clog the elevator exit which is better than to misdirect trains.
		local entity = train.entity
		lock_train(entity)
		if owns() then send_alert(map_data, entity) end
	end

	local station = nil
	if found_cybersyn_stop.stop_type == STATUS_P and train.p_station_id == found_cybersyn_stop.stop_id then
		station = validate(map_data.stations[train.p_station_id], send_alert_station_of_train_broken)
	elseif found_cybersyn_stop.stop_type == STATUS_R and train.r_station_id == found_cybersyn_stop.stop_id then
		station = validate(map_data.stations[train.r_station_id], send_alert_station_of_train_broken)
	elseif found_cybersyn_stop.stop_type == STATUS_F and train.refueler_id == found_cybersyn_stop.stop_id then
		station = validate(map_data.refuelers[train.refueler_id], send_alert_refueler_of_train_broken)
	-- Depot records are permanent records at the end of the schedule and are possibly shared by a train group.
	-- As a consequence they cannot have any identifying information on them.
	elseif found_cybersyn_stop.stop_type == STATUS_D and not train.use_any_depot then
		local depot = map_data.depots[train.depot_id]
		if depot and depot.entity_stop.valid and depot.entity_stop.backer_name ~= found_cybersyn_stop.schedule_record.station then
			return schedule_offset
		end
		station = validate(depot, send_alert_depot_of_train_broken)
	end

	if not owns() or not schedule.valid or train.entity.manual_mode then return end
	if not station then
		return schedule_offset -- no change to schedule
	end

	-- Factorio does not allow adding temporary rail stops on different surfaces.
	local rolling_stock = get_any_train_entity(train.entity)
	if not rolling_stock or rolling_stock.surface_index ~= station.entity_stop.surface_index then
		return schedule_offset
	end

	local real_index = found_cybersyn_stop.schedule_index + schedule_offset
	local is_current_destination = schedule.current == real_index
	local stop = station.entity_stop
	local direct_to_station = create_direct_to_station_order(stop)
	local function attached()
		return owns() and stop.valid and not station.removing and stop.connected_rail == direct_to_station.rail
			and stop.connected_rail_direction == direct_to_station.rail_direction
	end
	if not orders.same_record(schedule.get_record({schedule_index = real_index}), found_cybersyn_stop.schedule_record)
		or not orders.insert_temporary(train.entity, schedule, real_index, {direct_to_station}, attached) then return end
	if is_current_destination then
		if schedule.current ~= real_index and schedule.current ~= real_index + 1 then return end
		schedule.go_to_station(real_index)
	end
	return schedule_offset + 1
end

---@param map_data MapData
---@param train Train
local function se_add_direct_to_station_orders(map_data, train, owns)
	-- schedule records can only contain references to rail entities on the same surface as the train
	-- this is why after every surface teleport we need to add the ones that could not be added earlier
	local schedule = train.entity.get_schedule()
	local records = schedule.get_records()
	if not records then return end
	---@type ScheduleSearchOptions
	local options = {
		search_index = schedule.current,
		abort_condition = se_is_elevator_schedule_record, -- stop at the next elevator transition
		include_depot = true,
	}

	local found_cybersyn_stop = find_next_cybersyn_stop(records, options)
	local schedule_offset = 0 -- we search through the initial snapshot of the schedule so we need to keep track of additions to it

	while found_cybersyn_stop and owns() and schedule.valid and not train.entity.manual_mode do
		schedule_offset = se_add_direct_to_station_order(map_data, train, schedule, found_cybersyn_stop, schedule_offset, owns)
		if not schedule_offset then return end
		options.search_index = found_cybersyn_stop.schedule_index + 1
		found_cybersyn_stop = find_next_cybersyn_stop(records, options)
	end
end

local function se_on_train_teleport_started(event)
	---@type MapData
	local map_data = storage
	local old_id = event.old_train_id_1

	local train = map_data.trains[old_id]
	if not train then return end
	-- NOTE: IMPORTANT, until se_on_train_teleport_finished_event is called map_data.trains[old_id] will reference an invalid train entity
	-- our events have either been set up to account for this or should be impossible to trigger until teleportation is finished
	train.se_is_being_teleported = true
	interface_raise_train_teleport_started(old_id)
end

local function se_on_train_teleport_finished(event)
	---@type MapData
	local map_data = storage
	---@type LuaTrain?
	local train_entity = event.train

	local old_id = event.old_train_id_1
	local train = map_data.trains[old_id]
	if not train then return end

	-- If the train entity is nil (e.g. a modded carriage prototype was removed
	-- between save and reload, splitting/destroying the train mid-teleport),
	-- treat it as a total loss: abort any active delivery and clean up.
	if not (train_entity and train_entity.valid) then
		train.se_is_being_teleported = nil
		game.print({"cybersyn-messages.train-lost-in-teleport"})
		remove_train(map_data, old_id, train)
		return
	end

	---@type uint
	local new_id = train_entity.id

	if new_id ~= old_id then
		local collision = map_data.trains[new_id]
		if collision and collision ~= train then
			-- A separately managed consist already owns the destination. Do not steal its booking.
			train.se_is_being_teleported = nil
			remove_train(map_data, old_id, train)
			return
		end
		if train.is_available then
			each_network(train.network_name, train.network_mask, function(name)
				local network = map_data.available_trains[name]
				if network and network[old_id] then network[new_id], network[old_id] = true, nil end
			end)
		end
		local depot = map_data.depots[train.depot_id]
		if depot and depot.available_train_id == old_id then depot.available_train_id = new_id end
		local phases = map_data.analytics and map_data.analytics.delivery_phases
		if phases and phases[old_id] then phases[new_id], phases[old_id] = phases[old_id], nil end
		local alerts = map_data.active_alerts
		if alerts and alerts[old_id] and not alerts[new_id] then
			alerts[new_id], alerts[old_id] = alerts[old_id], nil
			alerts[new_id][1] = train_entity
		end
		map_data.trains[new_id], map_data.trains[old_id] = train, nil
	end
	train.se_is_being_teleported = nil
	train.entity = train_entity
	train.in_interrupt = train_in_interrupt(train_entity)
	if train.last_state ~= train_entity.state then train.last_state, train.state_tick = train_entity.state, game.tick end

	if train.se_awaiting_removal then
		train.se_awaiting_removal = nil
		local route = orders.capture_route(train_entity)
		remove_train(map_data, new_id, train)
		if not map_data.trains[new_id] and orders.unchanged(train_entity, route) then
			lock_train(train_entity)
			if train_entity.valid and not map_data.trains[new_id] then send_alert_station_of_train_broken(map_data, train_entity) end
		end
		return
	end
	local function arrived()
		return train_entity.valid and train_entity.id == new_id and train.entity == train_entity
			and map_data.trains[new_id] == train and not train.removing and not train.se_is_being_teleported
	end
	local manifest, fuel, depot, group = train.manifest, train.refueler_id, train.depot_id, train_entity.group
	local function owns()
		return arrived() and train.manifest == manifest and train.refueler_id == fuel
			and train.depot_id == depot and train_entity.group == group
	end
	local legacy, pending = train.se_awaiting_rename, train.se_awaiting_renames
	train.se_awaiting_rename, train.se_awaiting_renames = nil, nil
	if legacy then rename_manifest_schedule(train.entity, legacy[1], legacy[2]) end
	for _, entry in pairs(pending or {}) do
		if not owns() then break end
		rename_manifest_schedule(train_entity, entry[1], entry[2])
	end
	if owns() then se_add_direct_to_station_orders(map_data, train, owns) end
	if arrived() then interface_raise_train_teleported(new_id, old_id) end
end

function ElevatorTravel.setup_se_compat()
	IS_SE_PRESENT = remote.interfaces["space-exploration"] ~= nil
	if not IS_SE_PRESENT then return end

	script.on_event(remote.call("space-exploration", "get_on_train_teleport_finished_event"), se_on_train_teleport_finished)
	script.on_event(remote.call("space-exploration", "get_on_train_teleport_started_event"), se_on_train_teleport_started)
end

---@param target { [string] : integer }? the network masks of the target
---@param network_masks { [string] : integer }? the network masks to check against
---@return boolean networks_match
function has_network_match(target, network_masks)
	if not (target and network_masks) then return true end

	for network, mask in pairs(network_masks) do
		if bit32.btest(target[network] or 0, mask) then return true end
	end
	return false
end

---@param surface_connections Cybersyn.SurfaceConnection[]
---@param network_masks { [string] : integer }?
---@return Cybersyn.ElevatorData[]?
local function se_get_elevators(surface_connections, network_masks)
	local elevators, i = {}, 0
	for _, connection in pairs(surface_connections) do
		if connection.entity1.valid and connection.entity2.valid and connection.entity1.name == Elevators.name_stop then
			local elevator = Elevators.from_unit_number(connection.entity1.unit_number)
			if elevator and elevator.cs_enabled and elevator.ground.stop.valid and elevator.orbit.stop.valid
				and Elevators.from_unit_number(connection.entity2.unit_number) == elevator
				and has_network_match(elevator.network_masks, network_masks) then
				i = i + 1
				elevators[i] = elevator
			end
		end
	end
	return i > 0 and elevators or nil
end

---@param elevator_name string
---@param is_train_in_orbit boolean
---@return AddRecordData
function ElevatorTravel.se_create_elevator_order(elevator_name, is_train_in_orbit)
	return {
		station = elevator_name .. (is_train_in_orbit and SE_ELEVATOR_ORBIT_SUFFIX or SE_ELEVATOR_PLANET_SUFFIX),
		temporary = true,
	}
end

---Creates a schedule record for the elevator that is closest to the given entity
---@param elevators Cybersyn.ElevatorData[] must be elevators on the surface of the given entity
---@param from LuaEntity
---@return AddRecordData?
---@return LuaEntity?
local function se_create_closest_elevator_travel(elevators, from)
	local closest, elevator_stop = 2100000000, nil
	local f_surface = from.surface_index

	for _, elevator in ipairs(elevators) do
		local stop = elevator[f_surface].stop
		local dist = get_dist(from, stop)
		if dist < closest then
			elevator_stop = stop
			closest = dist
		end
	end

	assert(elevator_stop, "travel_data не содержит лифтов")
	return {
		station = elevator_stop.backer_name,
		temporary = true,
	}, elevator_stop
end

---@class SeScheduleBuilder : ScheduleBuilder
---@field private elevators Cybersyn.ElevatorData[]
local SeScheduleBuilder = ScheduleBuilder:derive()

---@protected
---@param elevators Cybersyn.ElevatorData[]
function SeScheduleBuilder:new(elevators)
	local instance = self:derive(ScheduleBuilder:new())
	instance.elevators = elevators
	return instance
end

---@param surface_from uint
---@param surface_to uint
---@param from LuaEntity
function SeScheduleBuilder:add_elevator_if_necessary(surface_from, surface_to, from)
	if surface_from ~= surface_to then
		local record, elevator_stop = se_create_closest_elevator_travel(self.elevators, from)
		self:add_surface_travel(record, elevator_stop)
		-- TODO se-ltn-glue has the option to add an additional clearance station that mitigates "destination limit stutter". Still needed with SE >= 0.7.13 / Factorio >= 2.0.45?
	end
end

---@param train LuaTrain
---@param depot_stop LuaEntity
---@param same_depot boolean
---@param p_stop LuaEntity
---@param p_schedule_settings Cybersyn.StationScheduleSettings
---@param r_stop LuaEntity
---@param r_schedule_settings Cybersyn.StationScheduleSettings
---@param manifest Manifest
---@param surface_connections Cybersyn.SurfaceConnection[]
---@param start_at_depot boolean?
---@return ScheduleBuilder?
function ElevatorTravel.se_set_manifest_schedule(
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

	local t_stock = train.front_stock
	if not t_stock then return end

	local d_surface = depot_stop.surface_index
	local t_surface = t_stock.surface_index
	local p_surface = p_stop.surface_index
	local r_surface = r_stop.surface_index
	-- The public schedule helper can also receive stale or unrelated links.
	local other = p_surface ~= d_surface and p_surface or r_surface ~= d_surface and r_surface or t_surface
	if other == d_surface or (t_surface ~= d_surface and t_surface ~= other)
		or (r_surface ~= d_surface and r_surface ~= other) then return end
	local elevators = ElevatorTravel.refuel_elevators(surface_connections, d_surface, other)
	if not elevators then return end

	local builder = SeScheduleBuilder:new(elevators)
	builder:use_ids()

	builder:add_elevator_if_necessary(t_surface, p_surface, t_stock)
	builder:add_loading_order(p_stop, manifest, p_schedule_settings)

	builder:add_elevator_if_necessary(p_surface, r_surface, p_stop)
	builder:add_unloading_order(r_stop, r_schedule_settings)

	builder:add_elevator_if_necessary(r_surface, d_surface, r_stop)
	-- there must be at least one surface travel, no need to deal with require_same_depot here

	return builder
end

-- Both kinds of route need rail-connected stops on the selected pair of surfaces.
function ElevatorTravel.refuel_elevators(connections, a, b)
	local result = {}
	for _, lift in ipairs(se_get_elevators(connections) or {}) do
		local left, right = lift[a] and lift[a].stop, lift[b] and lift[b].stop
		if left and left.valid and left.connected_rail and right and right.valid and right.connected_rail then
			result[#result + 1] = lift
		end
	end
	return result[1] and result or nil
end

---@param map_data MapData
---@param data RefuelSchedulingData
---@return ScheduleBuilder?
function ElevatorTravel.se_add_refueler_schedule(map_data, data)
	local elevators = data.refuel_elevators
	if not elevators then return end -- surface_connections contained no elevators

	local builder = SeScheduleBuilder:new(elevators)
	builder:use_ids()

	builder:add_elevator_if_necessary(data.t_surface, data.f_surface, data.t_stock)
	builder:add_refuel_order(data.f_stop)

	builder:add_elevator_if_necessary(data.f_surface, data.train.depot_surface_id, data.f_stop)
	-- there must be at least one surface travel, no need to deal with require_same_depot here

	return builder
end
