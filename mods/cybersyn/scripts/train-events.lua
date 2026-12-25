--By Mami
local min = math.min
local schedule_refuel = require("scripts.refuel-route")
local analytics = require("scripts.analytics")
local stats = require("scripts.stats")
local cleanup = require("scripts.train-cleanup")
local orders = require("scripts.delivery-orders")
local remove_and_lock_train = require("scripts.layout").remove_and_lock_train
local diag = require("scripts.diag")

local NO_FLUIDS = {}

-- One filter table for every count of check_cargo (the engine reads it during the call and keeps nothing).
local COUNT_FILTER = { name = "", quality = "normal" }
-- Percent of a fluid manifest that may be short at the provider or left at the requester before the log records it:
-- fluid transfers rarely end on the exact amount. Items count any shortfall.
local FLUID_TOLERANCE = 2

--- Cargo against the manifest as the train leaves its provider (`at_r` false) or requester. The P side also drives
--- the unexpected-cargo alert, so the log keeps one row for it (the unexpected_cargo event, not an alert event).
--- @param map_data MapData
--- @param train Train
--- @param station Station?
--- @param at_r boolean
local function check_cargo(map_data, train_id, train, station, at_r)
	local manifest = train.manifest
	if not manifest then return end
	local d = map_data.diag
	local alert = not at_r and mod_settings.alert_unexpected_cargo
	if not (d or alert) then return end
	if not at_r and not station.entity_stop.valid then return end
	local entity = train.entity
	local has_fluid = (train.fluid_capacity or 0) > 0
	-- The usual departure has nothing to report: a few counts prove that without building the contents tables.
	if at_r then
		if entity.get_item_count() == 0 and not (has_fluid and entity.get_fluid_count() >= 1) then return end
	else
		local items, fluid, clean = 0, 0, true
		for _, m in ipairs(manifest) do
			if m.type == "fluid" then
				local n = entity.get_fluid_count(m.name)
				if n < m.count * (1 - FLUID_TOLERANCE / 100) then
					clean = false
					break
				end
				fluid = fluid + n
			else
				local q = COUNT_FILTER
				q.name, q.quality = m.name, m.quality or "normal"
				local n = entity.get_item_count(q)
				if n < m.count then
					clean = false
					break
				end
				items = items + n
			end
		end
		if clean and entity.get_item_count() == items and not (has_fluid and entity.get_fluid_count() >= fluid + 1) then
			return
		end
	end
	local contents = entity.get_contents()
	local fluids = has_fluid and entity.get_fluid_contents() or NO_FLUIDS
	local findings, item_extra = diag.cargo_check(manifest, contents, fluids, FLUID_TOLERANCE, at_r)
	if not findings[1] then return end
	if alert and station and item_extra then
		send_alert_unexpected_cargo(map_data, entity, station.entity_stop)
	end
	if d then
		if at_r then
			diag.cargo_events(d, findings, train_id, train, train.r_station_id, train.p_station_id)
		else
			diag.cargo_events(d, findings, train_id, train, train.p_station_id, train.r_station_id)
		end
	end
end

---@param map_data MapData
---@param station Station
---@param manifest Manifest?
---@param sign int?
local function set_comb1(map_data, station, manifest, sign)
	local comb = station.entity_comb1
	if comb.valid then
		if manifest then
			local signals = {}
			for i, item in ipairs(manifest) do
				signals[i] = {
					value = { type = item.type, name = item.name, quality = item.quality or "normal", comparator = "=" },
					min = sign * item.count,
				}
			end
			set_combinator_output(map_data, comb, signals)
		else
			set_combinator_output(map_data, comb, nil)
		end
	end
end

---@param map_data MapData
---@param train_id uint
---@param train Train
---@param cause DiagFail? DIAG_FAIL_* for the diagnostics log
function on_failed_delivery(map_data, train_id, train, cause)
	-- Synchronous failure listeners can ask to remove the same train again.
	if not train.manifest or map_data.trains[train_id] ~= train then return end
	-- The owner must either change this train's status or remove it after this call.
	local p_station_id = train.p_station_id --[[@as uint]]
	local r_station_id = train.r_station_id --[[@as uint]]
	local manifest = train.manifest --[[@as Manifest]]
	local is_p_in_progress = train.status == STATUS_TO_P or train.status == STATUS_P
	local is_r_in_progress = is_p_in_progress or train.status == STATUS_TO_R or train.status == STATUS_R
	if is_p_in_progress then
		local station = map_data.stations[p_station_id]
		if station then
			remove_manifest(map_data, station, manifest, 1)
			if train.status == STATUS_P then
				set_comb1(map_data, station, nil)
				unset_wagon_combs(map_data, station)
			end
		end
	end
	if is_r_in_progress then
		local station = map_data.stations[r_station_id]
		if station then
			remove_manifest(map_data, station, manifest, -1)
			if train.status == STATUS_R then
				set_comb1(map_data, station, nil)
				unset_wagon_combs(map_data, station)
			end
		end
	end
	cleanup.restore_wagons(train)
	train.provider_fluid_reserve, train.provider_locked_slots = nil, nil
	local phases = map_data.analytics and map_data.analytics.delivery_phases
	if phases then phases[train_id] = nil end
	if map_data.diag then
		diag.delivery_failed(cause, train_id, train, p_station_id, r_station_id, is_p_in_progress, is_r_in_progress)
	end
	train.r_station_id = nil
	train.p_station_id = nil
	train.manifest = nil
	train.at_delivery_stop, train.stuck_departure = nil, nil
	interface_raise_train_failed_delivery(train_id, is_p_in_progress, p_station_id, is_r_in_progress, r_station_id,
		manifest)
end

---@param map_data MapData
---@param train_id uint
---@param train Train
function add_available_train(map_data, train_id, train)
	if train.removing or train.dispatching or train.manifest or train.refueler_id or train.is_available
		or map_data.trains[train_id] ~= train then return end
	if train.network_name then
		local f, a
		if train.network_name == NETWORK_EACH then
			f, a = next, train.network_mask
		else
			f, a = once, train.network_name
		end
		for network_name in f, a do
			local network = map_data.available_trains[network_name]
			if not network then
				network = {}
				map_data.available_trains[network_name] = network
			end
			if not network[train_id] then
				network[train_id] = true
				stats.available_changed(network_name, 1)
			end
		end
		train.is_available = true
		interface_raise_train_available(train_id)
	end
end
-- train_removed and train_available listeners run synchronously. An old
-- depot pointer must not authorize schedule writes after a new dispatch.
local function can_park(map_data, train_id, train, depot_id, depot)
	local entity = train.entity
	return map_data.trains[train_id] == train and map_data.depots[depot_id] == depot and not depot.removing
		and entity and entity.valid and entity.id == train_id and depot.entity_stop.valid and depot.entity_comb.valid
		and entity.station == depot.entity_stop and not train.removing and not train.dispatching
		and not train.manifest and not train.refueler_id and not train.se_is_being_teleported
end

local function parked(map_data, train_id, train, depot_id, depot)
	return train.status == STATUS_D and train.depot_id == depot_id and depot.available_train_id == train_id
		and not train.in_interrupt and can_park(map_data, train_id, train, depot_id, depot)
end

---@param map_data MapData
---@param mod_settings CybersynModSettings
---@param depot_id uint
---@param depot Depot
---@param train_id uint
---@param train Train
function add_available_train_to_depot(map_data, mod_settings, train_id, train, depot_id, depot)
	if not can_park(map_data, train_id, train, depot_id, depot) then return end
	local previous_id = depot.available_train_id
	if previous_id and previous_id ~= train_id then
		local previous = map_data.trains[previous_id]
		if previous and previous.status == STATUS_D and previous.depot_id == depot_id then
			remove_train(map_data, previous_id, previous)
		end
		if not can_park(map_data, train_id, train, depot_id, depot) then return end
		local replacement = depot.available_train_id
		if replacement and replacement ~= previous_id and replacement ~= train_id then return end
	end
	if train.is_available or train.depot_id then remove_available_train(map_data, train_id, train) end
	train.skip_path_checks_until, train.stuck_departure, train.at_delivery_stop = nil, nil, nil
	local comb = depot.entity_comb
	if comb.valid then
		stats.train_networks_changed(train, -1)
		set_train_from_comb(mod_settings, train, comb)
		stats.train_networks_changed(train, 1)
	end
	depot.available_train_id = train_id
	train.depot_id = depot_id
	train.depot_surface_id = depot.entity_stop.surface_index
	train.status = STATUS_D

	add_available_train(map_data, train_id, train)
	if not parked(map_data, train_id, train, depot_id, depot) then return end
	if map_data.diag and map_data.diag.full then diag.train_event(DIAG_KIND_RETURNED, train_id, train, depot_id) end
	return true
end
---@param map_data MapData
---@param train_id uint
---@param train Train
function remove_available_train(map_data, train_id, train)
	if train.is_available then
		train.is_available = nil
		local f, a
		if train.network_name == NETWORK_EACH then
			f, a = next, train.network_mask
		else
			f, a = once, train.network_name
		end
		for network_name in f, a do
			local network = map_data.available_trains[network_name]
			if network then
				if network[train_id] then
					network[train_id] = nil
					stats.available_changed(network_name, -1)
				end
				if next(network) == nil then
					map_data.available_trains[network_name] = nil
				end
			end
		end
	end
	-- A train can be parked in a depot whose network signal was cleared: no network membership, still a parked id.
	local depot = map_data.depots[train.depot_id]
	if depot and depot.available_train_id == train_id then
		depot.available_train_id = nil
		return true
	end
	return false
end

---@param map_data MapData
---@param depot_id uint
---@param depot Depot
---@param train_entity LuaTrain
local function on_train_arrives_depot(map_data, depot_id, depot, train_entity)
	if depot.removing then return end
	local is_train_empty = train_entity.get_item_count() == 0 and train_entity.get_fluid_count() == 0
	local train_id = train_entity.id
	local train = map_data.trains[train_id]
	local arrival
	if not train then
		arrival = orders.depot_route(train_entity, depot.entity_stop)
		if not arrival then return end
	end
	local function still_here()
		return train_entity.valid and map_data.trains[train_id] == train and map_data.depots[depot_id] == depot
			and not depot.removing and depot.entity_stop.valid and depot.entity_comb.valid
			and train_entity.station == depot.entity_stop and (not train or (train.entity == train_entity
				and not train.removing and not train.dispatching and not train.se_is_being_teleported and not train.manifest))
	end
	local function still_parked() return parked(map_data, train_id, train, depot_id, depot) end
	local function install_base()
		-- A train_available listener can install another route at the same
		-- stop without moving the rolling stock or changing the parked id.
		if orders.unchanged(train_entity, arrival) and still_parked()
			and set_depot_schedule(train_entity, depot.entity_stop.backer_name, still_parked) then return true end
		-- A rejected base must not leave the provisional row advertised for dispatch.
		if still_parked() then remove_train(map_data, train_id, train) end
	end
	if train then
		if train.removing or train.dispatching or train.se_is_being_teleported then return end
		if train.status == STATUS_D and depot.available_train_id == train_id and train.depot_id == depot_id then return end
		arrival = orders.capture_route(train_entity)
		if train.status == STATUS_TO_D then
			--shouldn't be possible to get train.status == STATUS_D
		elseif train.status == STATUS_TO_D_BYPASS or train.status == STATUS_D then
			remove_available_train(map_data, train_id, train)
		elseif mod_settings.react_to_train_early_to_depot then
			if train.manifest then
				local status = train.status
				on_failed_delivery(map_data, train_id, train, DIAG_FAIL_EARLY_TO_DEPOT)
				if not still_here() or train.status ~= status or train.refueler_id or train.is_available then return end
				if not orders.unchanged(train_entity, arrival) then
					remove_train(map_data, train_id, train)
					return
				end
				is_train_empty = train_entity.get_item_count() == 0 and train_entity.get_fluid_count() == 0
			end
			cleanup.release_refueler(map_data, train)
			send_alert_unexpected_train(train.entity)
		else
			return
		end
		if is_train_empty or mod_settings.allow_cargo_in_depot then
			local old_status = train.status
			if not add_available_train_to_depot(map_data, mod_settings, train_id, train, depot_id, depot) then return end
			if not install_base() then return end
			if still_parked() then interface_raise_train_status_changed(train_id, old_status, STATUS_D) end
		else
			--train still has cargo
			local status = train.status
			lock_train_to_depot(train_entity, depot.entity_stop.backer_name, still_here)
			if not train_entity.valid or map_data.trains[train_id] ~= train or train.status ~= status or train.manifest then return end
			remove_train(map_data, train_id, train)
			if not train_entity.valid or map_data.trains[train_id] then return end
			send_alert_nonempty_train_in_depot(map_data, train_entity)
		end
	elseif is_train_empty or mod_settings.allow_cargo_in_depot then
		--NOTE: only place where new Train
		train = {
			entity = train_entity,
			--layout_id = set_train_layout,
			--item_slot_capacity = set_train_layout,
			--fluid_capacity = set_train_layout,
			--status = add_available_train_to_depot,
			p_station_id = 0,
			r_station_id = 0,
			manifest = nil,
			last_manifest_tick = map_data.total_ticks,
			has_filtered_wagon = nil,
			--is_available = add_available_train_to_depot,
			--depot_id = add_available_train_to_depot,
			--use_any_depot = add_available_train_to_depot,
			--disable_bypass = add_available_train_to_depot,
			--network_name = add_available_train_to_depot,
			--network_mask = add_available_train_to_depot,
			--priority = add_available_train_to_depot,
			last_state = train_entity.state,
			state_tick = game.tick,
			seen_tick = game.tick,
			in_interrupt = false, -- depot_route rejected every interrupt before registration
		} --[[@as Train]]
		set_train_layout(map_data, train)
		map_data.trains[train_id] = train
		if not add_available_train_to_depot(map_data, mod_settings, train_id, train, depot_id, depot) then
			-- A provisional row owns a layout even if the previous train's
			-- removal listener took the depot before we could park this one.
			if map_data.trains[train_id] == train and train.status == nil and not train.dispatching then
				remove_train(map_data, train_id, train)
			end
			return
		end
		if not install_base() then return end
		if still_parked() then interface_raise_train_created(train_id, depot_id) end
	else
		lock_train_to_depot(train_entity, depot.entity_stop.backer_name, still_here)
		if not train_entity.valid or map_data.trains[train_id] then return end
		send_alert_nonempty_train_in_depot(map_data, train_entity)
	end
	if not is_train_empty and train_entity.valid then
		interface_raise_train_nonempty_in_depot(depot_id, train_entity, train_id)
	end
end
---@param map_data MapData
---@param station Station
---@param train_id uint
---@param train Train
local function on_train_arrives_station(map_data, station, train_id, train)
	---@type uint
	if train.status == STATUS_TO_P then
		train.status = STATUS_P
		set_comb1(map_data, station, train.manifest, -1)
		set_p_wagon_combs(map_data, station, train)
		-- Record phase: arrived at provider
		analytics.record_phase_arrive_provider(map_data, train_id)
		if map_data.diag and map_data.diag.full then diag.train_event(DIAG_KIND_ARRIVE_P, train_id, train, train.p_station_id) end
		interface_raise_train_status_changed(train_id, STATUS_TO_P, STATUS_P)
	elseif train.status == STATUS_TO_R then
		train.status = STATUS_R
		set_comb1(map_data, station, train.manifest, 1)
		set_r_wagon_combs(map_data, station, train)
		-- Record phase: arrived at requester
		analytics.record_phase_arrive_requester(map_data, train_id)
		if map_data.diag and map_data.diag.full then diag.train_event(DIAG_KIND_ARRIVE_R, train_id, train, train.r_station_id) end
		interface_raise_train_status_changed(train_id, STATUS_TO_R, STATUS_R)
	end
end

---@param map_data MapData
---@param refueler Refueler
---@param train_id uint
---@param train Train
local function on_train_arrives_refueler(map_data, refueler, train_id, train)
	if train.status == STATUS_TO_F then
		train.status = STATUS_F
		train.refuel_tick = game.tick
		set_refueler_combs(map_data, refueler, train)
		interface_raise_train_status_changed(train_id, STATUS_TO_F, STATUS_F)
	end
end

---@param map_data MapData
---@param train_id uint
---@param train Train
---@param old_status uint
---@param status uint? STATUS_TO_D (the default) or STATUS_TO_D_BYPASS
function send_train_to_depot(map_data, train_id, train, old_status, status)
	train.status = status or STATUS_TO_D
	local depot = map_data.depots[train.depot_id]
	if not train.use_any_depot and depot and depot.entity_stop.valid and train.entity.valid then
		color_train_by_stop(train.entity, depot.entity_stop)
	end
	interface_raise_train_status_changed(train_id, old_status, train.status)
end

-- Shared by explicit manager and remote cancellations. Never turn a failed
-- return into a reported departure, or overwrite a failure listener's route.
function fail_delivery_and_return(map_data, train_id, train, cause)
	local entity, old, id = train.entity, train.status, train.depot_id
	local depot = map_data.depots[id]
	local route = not train.se_is_being_teleported and orders.capture_route(entity)
	on_failed_delivery(map_data, train_id, train, cause)
	local function unassigned()
		return map_data.trains[train_id] == train and train.status == old and not train.manifest
			and not train.is_available and not train.refueler_id and not train.removing and not train.dispatching
	end
	if not STATUS_ON_DELIVERY[old] or not unassigned() then return end
	if train.se_is_being_teleported then train.se_awaiting_removal = true; return end
	if train.entity ~= entity then return end
	local function owns()
		return unassigned() and not train.se_is_being_teleported and train.entity == entity and entity and entity.valid
			and entity.id == train_id and train.depot_id == id and depot and not depot.removing
			and map_data.depots[id] == depot and depot.entity_stop.valid and depot.entity_comb.valid
	end
	if not owns() then
		if entity and entity.valid and orders.unchanged(entity, route) then lock_train(entity) end
	elseif orders.unchanged(entity, route) and set_depot_schedule(entity, depot.entity_stop.backer_name, owns) and owns() then
		send_train_to_depot(map_data, train_id, train, old)
		return
	end
	-- The manifest is gone. Retire only our own stranded delivery row, not
	-- any follow-up dispatch or a train in an elevator handoff.
	if unassigned() and train.entity == entity and not train.se_is_being_teleported then
		remove_train(map_data, train_id, train)
	end
end

---@param map_data MapData
---@param mod_settings CybersynModSettings
---@param train_id uint
---@param train Train
local function on_train_leaves_stop(map_data, mod_settings, train_id, train)
	-- The rail order arms the outputs, but only the named visit can finish the leg.
	-- A silent removal can invalidate the stop before on_object_destroyed runs.
	if train.at_delivery_stop == false then return end
	train.at_delivery_stop, train.stuck_departure = nil, nil
	local status = train.status
	if status == STATUS_P or status == STATUS_R then
		local id = status == STATUS_P and train.p_station_id or train.r_station_id
		local station = map_data.stations[id]
		if station and not station.entity_stop.valid then return on_station_broken(map_data, id, station) end
	elseif status == STATUS_F then
		local refueler = map_data.refuelers[train.refueler_id]
		if refueler and not refueler.entity_stop.valid then return on_refueler_broken(map_data, train.refueler_id, refueler) end
	end
	if train.status == STATUS_P then
		train.status = STATUS_TO_R
		local p_station = map_data.stations[train.p_station_id]
		if p_station then
			remove_manifest(map_data, p_station, train.manifest, 1)
			set_comb1(map_data, p_station, nil)
			unset_wagon_combs(map_data, p_station)

			check_cargo(map_data, train_id, train, p_station, false)
		end
		cleanup.restore_wagons(train)
		train.provider_fluid_reserve, train.provider_locked_slots = nil, nil
		local r_station = map_data.stations[train.r_station_id]
		if not r_station or not r_station.entity_stop.valid then
			-- Requester station removed, delivery cannot continue
			return remove_and_lock_train(map_data, train_id, train, send_alert_station_of_train_broken)
		end
		color_train_by_stop(train.entity, r_station.entity_stop)
		-- Record phase: left provider (loading complete)
		analytics.record_phase_leave_provider(map_data, train_id)
		if map_data.diag and map_data.diag.full then diag.train_event(DIAG_KIND_LEAVE_P, train_id, train, train.p_station_id) end
		interface_raise_train_status_changed(train_id, STATUS_P, STATUS_TO_R)
	elseif train.status == STATUS_R then
		local station = map_data.stations[train.r_station_id]
		if station then
			remove_manifest(map_data, station, train.manifest, -1)
			set_comb1(map_data, station, nil)
			unset_wagon_combs(map_data, station)
		end
		--complete delivery
		-- Record delivery completion for analytics (after unloading)
		analytics.record_delivery_complete(map_data, train_id)
		local slow, slow_hash, slow_ticks, slow_avg = stats.record_delivery_complete(train)
		if slow then diag.slow_delivery(train, slow_hash, slow_ticks, slow_avg) end
		if map_data.diag then check_cargo(map_data, train_id, train, station, true) end
		if map_data.diag and map_data.diag.full then diag.train_event(DIAG_KIND_LEAVE_R, train_id, train, train.r_station_id) end
		train.p_station_id = nil
		train.r_station_id = nil
		train.manifest = nil
		--add to available trains for depot bypass
		if not validate_train_base_schedule(map_data, train_id, train) then
			return -- train already removed from Cybersyn
		end

		local fuel_fill = 1
		if mod_settings.fuel_threshold < 1 then
			for _, v in pairs(train.entity.locomotives) do
				for _, loco in pairs(v) do
					local inv = loco.get_fuel_inventory()
					if inv then
						local inv_size = #inv
						if inv_size > 0 then
							local fuel_total = 0
							---@type uint
							for i = 1, inv_size do
								local item = inv[i]
								if item.valid_for_read then
									fuel_total = fuel_total + item.count / get_stack_size(map_data, item.name)
								end
							end
							fuel_fill = min(fuel_fill, fuel_total / inv_size)
						end
					end
				end
			end
		end
		if fuel_fill > mod_settings.fuel_threshold then
			--if fuel_fill == 1, it's probably a modded electric train
			if not train.disable_bypass then
				train.status = STATUS_TO_D_BYPASS
				add_available_train(map_data, train_id, train)
				-- The availability event may immediately dispatch or retire the train.
				if map_data.trains[train_id] ~= train or train.status ~= STATUS_TO_D_BYPASS or not train.entity.valid then return end
				send_train_to_depot(map_data, train_id, train, STATUS_R, STATUS_TO_D_BYPASS)
				return
			end
		elseif schedule_refuel(map_data, mod_settings, train_id, train) then
			return
		end
		if map_data.trains[train_id] ~= train or not train.entity.valid or train.status ~= STATUS_R
			or train.removing or train.dispatching or train.manifest or train.refueler_id then return end
		--the train has not qualified for depot bypass nor refueling
		send_train_to_depot(map_data, train_id, train, STATUS_R)
	elseif train.status == STATUS_F then
		cleanup.release_refueler(map_data, train)
		if not train.disable_bypass then
			train.status = STATUS_TO_D_BYPASS
			add_available_train(map_data, train_id, train)
			if map_data.trains[train_id] ~= train or train.status ~= STATUS_TO_D_BYPASS or not train.entity.valid then return end
		else
			train.status = STATUS_TO_D
		end
		send_train_to_depot(map_data, train_id, train, STATUS_F, train.status)
	elseif train.status == STATUS_D then
		--The train is leaving the depot without a manifest, the player likely intervened
		remove_train(map_data, train_id, train)
	end
end


---@param map_data MapData
---@param train_id uint
---@param train Train
function on_train_broken(map_data, train_id, train)
	--NOTE: train.entity is only absent if the train is climbing a space elevator as of 0.5.0
	if not train.se_is_being_teleported then
		remove_train(map_data, train_id, train)
	end
end
---@param map_data MapData
---@param pre_train_id uint
local function on_train_modified(map_data, pre_train_id)
	local train = map_data.trains[pre_train_id]
	--NOTE: train.entity is only absent if the train is climbing a space elevator as of 0.5.0
	if train and not train.se_is_being_teleported then
		remove_train(map_data, pre_train_id, train)
	end
end


---Whether the train is inside an interrupt: any of its schedule records was inserted by one. Interrupt records exist
---exactly from the insert event to the removal event, while `current` still points at the record being left when the
---insert event fires, so the current record alone would read false for the whole interrupt (measured on 2.1.23).
---@param entity LuaTrain
---@return boolean in_interrupt
---@return boolean empty
local function schedule_flags(entity)
	local schedule = entity.get_schedule()
	local count = schedule.get_record_count()
	for i = 1, count do
		local record = schedule.get_record({ schedule_index = i })
		if record and record.created_by_interrupt then return true, false end
	end
	return false, count == 0
end

function train_in_interrupt(entity)
	return (schedule_flags(entity))
end

local function lost_route(entity, train)
	return (train.manifest or train.refueler_id)
		and (entity.state == defines.train_state.no_schedule or entity.manual_mode)
		and entity.get_schedule().get_record_count() == 0
end

---Schedule changes made while the mod was not loaded raised no event, so every cached flag is recomputed.
---@param map_data MapData
function refresh_train_interrupts(map_data)
	for _, train in pairs(map_data.trains) do
		local entity = train.entity
		if entity and entity.valid then train.in_interrupt = train_in_interrupt(entity) end
	end
end

---Keeps Train.in_interrupt current for the dispatcher, which reads it instead of the schedule. Fires on every record
---insert and removal, interrupts and Cybersyn's own schedule writes included, before the writing call returns; an
---interrupt's insert fires before `current` moves, and go_to_station raises nothing (measured on 2.1.23).
---@param event EventData.on_train_schedule_changed
function on_train_schedule_changed(event)
	local train_e = event.train
	if not (train_e and train_e.valid) then return end
	local train = storage.trains[train_e.id]
	if train then
		local interrupted, empty = schedule_flags(train_e)
		train.in_interrupt = interrupted
		-- Clearing an already manual train need not change its state. A route
		-- replacement can also be briefly empty, so wait for the settled train.
		if empty and (train.manifest or train.refueler_id) and not train.removing
			and not train.dispatching and not train.se_is_being_teleported then
			local pending = storage.pending_depot_arrivals or {}
			storage.pending_depot_arrivals = pending
			pending[train_e.id] = { entity = train_e, tick = game.tick, owner = train }
		end
		-- Script writes (Cybersyn's own, interrupts) carry no player; only a player's edit goes to the log.
		local player_index = event.player_index
		if player_index then
			local d = storage.diag
			if d then diag.schedule_edited(d, train_e.id, train, player_index, train_e.group) end
		end
	end
end

function on_train_built(event)
	local train_e = event.train
	-- The same consist can be rebuilt several times before the deferred pass.
	-- Discard already superseded candidates, not an id queued by a later listener.
	local function retire(id)
		if not id then return end
		local pending = storage.pending_depot_arrivals
		if pending and pending[id] and not pending[id].entity.valid then pending[id] = nil end
		on_train_modified(storage, id)
	end
	retire(event.old_train_id_1)
	if event.old_train_id_2 ~= event.old_train_id_1 then retire(event.old_train_id_2) end
	local train = train_e and train_e.valid and storage.trains[train_e.id]
	if train then
		train.in_interrupt = train_in_interrupt(train_e)
	elseif train_e and train_e.valid and (event.old_train_id_1 or event.old_train_id_2) then
		-- A sequence of rolling-stock replacements can produce several short-lived ids before the
		-- final train gets its schedule and automatic mode back. Don't guess which half owns a trip.
		local pending = storage.pending_depot_arrivals or {}
		storage.pending_depot_arrivals = pending
		pending[train_e.id] = { entity = train_e, tick = game.tick }
	end
end

function flush_pending_depot_arrivals()
	local pending = storage.pending_depot_arrivals
	if not pending then return end
	storage.pending_depot_arrivals = nil
	for id, entry in pairs(pending) do
		-- A depot candidate has no owner. An empty-route check belongs only
		-- to the exact registration that received the edit, never its successor.
		local entity, owner = entry.entity, entry.owner
		if storage.trains[id] == owner and entity.valid and entity.id == id then
			if entry.tick >= game.tick then
				storage.pending_depot_arrivals = storage.pending_depot_arrivals or {}
				storage.pending_depot_arrivals[id] = entry
			elseif owner then
				if owner.entity == entity and not owner.removing and not owner.dispatching
					and not owner.se_is_being_teleported and lost_route(entity, owner) then
					validate_train_base_schedule(storage, id, owner)
				end
			elseif not entity.manual_mode and entity.state == defines.train_state.wait_station then
				local stop, stock = entity.station, get_any_train_entity(entity)
				local depot = stop and stop.valid and storage.depots[stop.unit_number]
				if depot and depot.entity_stop == stop and depot.entity_comb.valid and stock and stock.force == stop.force
					and entity.speed == 0 and stop.get_stopped_train() == entity then
					on_train_arrives_depot(storage, stop.unit_number, depot, entity)
				end
			end
		end
	end
end

-- A rail waypoint normally arms the combinators before the named visit.
-- An ID-tagged trip can also arrive without that waypoint. Never count an
-- arrival at a namesake as the reserved stop, or consume an interrupt.
local function delivery_arrival(map_data, train_id, train, stop)
	local status = train.status
	local id, phase
	if status == STATUS_TO_P or status == STATUS_P then id, phase = train.p_station_id, STATUS_P
	elseif status == STATUS_TO_R or status == STATUS_R then id, phase = train.r_station_id, STATUS_R
	elseif status == STATUS_TO_F or status == STATUS_F then id, phase = train.refueler_id, STATUS_F
	else return end
	if status == phase then train.at_delivery_stop = false end
	local target = (phase == STATUS_F and map_data.refuelers or map_data.stations)[id]
	if not target or target.removing or not target.entity_stop.valid then return end
	local entity = train.entity
	local schedule = entity.get_schedule()
	if schedule.get_record_count() == 0 then return end
	local record = schedule.get_record({ schedule_index = schedule.current })
	if not record or record.created_by_interrupt or not record.temporary or record.station ~= stop.backer_name then return end
	local marker = find_next_cybersyn_stop({record}, {})
	if marker and (marker.stop_type ~= phase or marker.stop_id ~= id) then return end
	if not marker and (status ~= phase or record.station ~= target.entity_stop.backer_name) then return end
	if stop ~= target.entity_stop then
		if mod_settings.react_to_train_at_incorrect_station then
			remove_and_lock_train(map_data, train_id, train, send_alert_train_at_incorrect_station)
		end
		return true
	end
	local stock = get_any_train_entity(entity)
	if not stock or stock.force ~= stop.force then return true end
	if status == phase then
		train.at_delivery_stop = true
	elseif phase == STATUS_F then
		if target.entity_comb.valid then
			train.at_delivery_stop = true
			on_train_arrives_refueler(map_data, target, train_id, train)
		end
	elseif target.entity_comb1.valid and (not target.entity_comb2 or target.entity_comb2.valid) then
		train.at_delivery_stop = true
		on_train_arrives_station(map_data, target, train_id, train)
	end
end

function on_train_changed(event)
	---@type MapData
	local map_data = storage
	local train_e = event.train --[[@as LuaTrain]]
	if not train_e.valid then return end
	local train_id = train_e.id

	local cybersyn_train = map_data.trains[train_id]
	if cybersyn_train then
		if cybersyn_train.removing or cybersyn_train.dispatching or cybersyn_train.se_is_being_teleported then return end
		-- During a synchronous failure/return the old status still names a
		-- station whose booking was already released.
		if STATUS_ON_DELIVERY[cybersyn_train.status] and not cybersyn_train.manifest then return end
		local state = train_e.state
		local old_state = cybersyn_train.last_state
		-- process_active_alerts calls this with a made-up event, so only a real change moves the timestamp.
		if state ~= old_state then
			local since = cybersyn_train.state_tick
			cybersyn_train.last_state = state
			cybersyn_train.state_tick = game.tick
			local d = map_data.diag
			if d and d.full then diag.train_state(train_id, cybersyn_train, old_state, since, state) end
		end
	end

	process_active_alerts(map_data, train_id)
	if not train_e.valid then return end

	-- An empty route cannot carry a booking to the next stop. Only a departure
	-- from the actual requester completes a delivery; a rail waypoint never does.
	if cybersyn_train and lost_route(train_e, cybersyn_train) then
		if cybersyn_train.status == STATUS_R and cybersyn_train.at_delivery_stop ~= false
			and (event.old_state == defines.train_state.wait_station or cybersyn_train.stuck_departure) then
			on_train_leaves_stop(map_data, mod_settings, train_id, cybersyn_train)
		else
			validate_train_base_schedule(map_data, train_id, cybersyn_train)
		end
		return
	end

	if train_e.state == defines.train_state.wait_station then
		local stop = train_e.station
		if stop and stop.valid and stop.type == "train-stop" then
			local current = map_data.trains[train_id]
			if current and current == cybersyn_train and delivery_arrival(map_data, train_id, current, stop) then return end
			if not train_e.valid or not stop.valid then return end
			-- Only a registered depot can take ownership of the arriving train.
			local id = stop.unit_number --[[@as uint]]
			local depot = map_data.depots[id]
			if depot then
				if depot.entity_comb.valid and depot.entity_stop.valid then
					local stock = get_any_train_entity(train_e)
					local schedule = train_e.get_schedule()
					local record = schedule.get_record_count() > 0 and schedule.get_record({ schedule_index = schedule.current })
					if not stock or stock.force ~= stop.force or not record or record.created_by_interrupt then return end
					-- Full admission for a fresh id is shared with the deferred rebuild path.
					if not map_data.trains[train_id] and (record.temporary or record.station ~= stop.backer_name) then return end
					on_train_arrives_depot(map_data, id, depot, train_e)
					if not train_e.valid or not stop.valid then return end
				else
					on_depot_broken(map_data, id, depot)
				end
			end

			-- Check for invalid usage of priority
			if stop.train_stop_priority ~= 50 then
				-- If train under control of Cybersyn arrives at non default priority station, alert user.
				local train = map_data.trains[train_id]
				if train then
					send_alert_station_non_default_priority(stop)
				end
			end
		else
			-- Arrived at stop specified by coordinates. This event fires
			-- slightly before the train arrives at the real target stop.
			-- NOTE: if Factorio API ever allows sending trains to particular
			-- stops, this will have to be changed.
			local train = map_data.trains[train_id]
			if train then
				local schedule = train_e.get_schedule()
				if schedule then
					local record = schedule.get_record_count() > 0 and schedule.get_record({ schedule_index = schedule.current })
					local rail = record and not record.created_by_interrupt and record.rail
					if rail and rail.valid then
						local id, station, is_station
						if train.status == STATUS_TO_P then
							id = train.p_station_id
							station = map_data.stations[id]
							is_station = true
						elseif train.status == STATUS_TO_R then
							id = train.r_station_id
							station = map_data.stations[id]
							is_station = true
						elseif train.status == STATUS_TO_F then
							id = train.refueler_id
							station = map_data.refuelers[id]
							is_station = false
						end
						local stock = get_any_train_entity(train_e)
						if id and station and orders.points_at(record, station.entity_stop)
							and stock and station.entity_stop.force == stock.force then
							if is_station then
								if station.entity_comb1.valid and (not station.entity_comb2 or station.entity_comb2.valid) then
									train.at_delivery_stop = false
									on_train_arrives_station(map_data, station, train_id, train)
								end
							elseif station.entity_comb.valid then
								train.at_delivery_stop = false
								on_train_arrives_refueler(map_data, station, train_id, train)
							end
						elseif is_station ~= nil then -- STATUS_TO_(P|R|F) but station is gone
							if record.temporary and not record.station then
								-- Allow temporary stops without removing the train from the network.
								-- This is required for mods like Space Exploration, which insert temporary
								-- waypoints when elevator exits are blocked.
								-- If the train waits here too long, the standard 'stuck train' timeout will still trigger.
								return
							end
							local alert = is_station and send_alert_station_of_train_broken or send_alert_refueler_of_train_broken
							remove_and_lock_train(map_data, train_id, train, alert)
						end
					end
				end
			end
		end
	elseif event.old_state == defines.train_state.wait_station then
		local train = map_data.trains[train_id]
		if train and train.at_delivery_stop ~= false then
			local path = train_e.path
			-- Keep the old distance heuristic for saves already at a stop and for non-delivery waits.
			if path and (train.at_delivery_stop or path.total_distance > 4) then
				-- Check if train has been misdirected along a long rail path due to
				-- the priority of the station at the end.
				local last_rail = path.rails[#path.rails]
				local to_stop = (last_rail and last_rail.valid) and
						(last_rail.get_rail_segment_stop(defines.rail_direction.front) or last_rail.get_rail_segment_stop(defines.rail_direction.back))
				if to_stop and to_stop.train_stop_priority ~= 50 then
					send_alert_station_non_default_priority(to_stop)
					-- The actual destination is checked on arrival, not inferred from priority.
				end

				on_train_leaves_stop(map_data, mod_settings, train_id, train)
			elseif not path and (train_e.state == defines.train_state.no_path or train_e.state == defines.train_state.destination_full) then
				-- There is no path to the next stop because path is broken/blocked
				-- or all candidate stops are full. Mark train and do cleanup later
				-- when the train becomes unblocked.
				train.stuck_departure = true
			elseif train_e.get_schedule().get_record_count() == 0 then
				-- There is no path when the schedule runs empty
				on_train_leaves_stop(map_data, mod_settings, train_id, train)
			end
		end
	elseif event.old_state == defines.train_state.no_path or event.old_state == defines.train_state.destination_full then
		local train = map_data.trains[train_id]
		if train and train.stuck_departure then
			if train_e.state == defines.train_state.on_the_path or train_e.state == defines.train_state.manual_control
				or (train_e.state == defines.train_state.no_schedule and train_e.get_schedule().get_record_count() == 0) then
				-- Match the immediate departure path when the schedule is cleared while blocked.
				train.stuck_departure = nil
				on_train_leaves_stop(map_data, mod_settings, train_id, train)
			end
		end
	end
end
