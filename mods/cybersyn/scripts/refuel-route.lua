-- Choose once across all of a train's networks. Refreshing a refueler can itself change
-- to_refuelers, so take the candidate ids first and match the freshly read masks afterwards.
local function connections(train, refueler, origin, destination, home)
	local other = origin == destination and home or destination
	local matched, routes, elevators
	each_network(train.network_name, train.network_mask, function(name, mask)
		if matched then return end
		local common = bit32.band(mask, get_network_mask(refueler, name))
		if common == 0 then return end
		if origin == other then matched, routes = true, {}; return end
		local allowed = Surfaces.find_surface_connections_masked(origin, other, name, common)
		if not allowed then return end
		routes = allowed
		elevators = IS_SE_PRESENT and ElevatorTravel.refuel_elevators(routes, origin, other)
		matched = not not elevators
	end)
	return routes, elevators
end

local function better(best, ready, priority, dist, id)
	if not best then return true end
	if ready ~= best.ready then return ready end
	if priority ~= best.priority then return priority > best.priority end
	if dist ~= best.dist then return dist < best.dist end
	return id < best.f_id
end

return function(map_data, settings, train_id, train)
	local stock = get_any_train_entity(train.entity)
	if not stock then return false end
	local origin, home = stock.surface_index, train.depot_surface_id
	local ids = {}
	each_network(train.network_name, train.network_mask, function(name)
		local members = map_data.to_refuelers[name]
		if members then for id in pairs(members) do ids[id] = true end end
	end)
	local best
	for id in pairs(ids) do
		local refueler = map_data.refuelers[id]
		if not refueler or refueler.removing then goto continue end
		local stop = refueler.entity_stop
		if not stop.valid or not refueler.entity_comb.valid then
			on_refueler_broken(map_data, id, refueler)
			if not stock.valid or not train.entity.valid or map_data.trains[train_id] ~= train then return false end
			goto continue
		end
		if stop.force ~= stock.force or refueler.trains_total >= stop.trains_limit
			or not is_train_allowed_to_travel(origin, stop.surface_index, home) then goto continue end
		set_refueler_from_comb(map_data, settings, id, refueler)
		if not (refueler.allows_all_trains or refueler.accepted_layouts[train.layout_id]) then goto continue end
		local target = stop.surface_index
		local routes, elevators = connections(train, refueler, origin, target, home)
		if routes then
			local same = origin == target and origin == home
			local ready = stop.connected_rail ~= nil and (same or not not elevators)
			local dist = get_dist(stock, stop)
			if better(best, ready, refueler.priority, dist, id) then
				best = {
					ready = ready, priority = refueler.priority, dist = dist,
					train = train, t_id = train_id, t_surface = origin, t_entity = train.entity, t_stock = stock,
					refueler = refueler, f_id = id, f_surface = target, f_stop = stop,
					all_same_surface = same, surface_connections = routes, refuel_elevators = elevators,
				}
			end
		end
		::continue::
	end
	if not best then return false end
	local function returning()
		return map_data.trains[train_id] == train and train.entity == best.t_entity and best.t_entity.valid
			and train.status == STATUS_R and not train.manifest and not train.refueler_id and not train.removing
			and not train.dispatching and not train.se_is_being_teleported and not best.t_entity.manual_mode
	end
	local function available()
		return map_data.refuelers[best.f_id] == best.refueler and not best.refueler.removing and best.refueler.entity_comb.valid
			and best.f_stop.valid and best.refueler.entity_stop == best.f_stop and best.f_stop.surface_index == best.f_surface
			and stock.valid and stock.force == best.f_stop.force and stock.surface_index == origin
			and best.refueler.trains_total < best.f_stop.trains_limit
	end
	if not returning() or not available() then return false end
	best.t_schedule = train.entity.get_schedule()
	train.dispatching = true
	local installed = add_refueler_schedule(map_data, best)
	train.dispatching = nil
	if not installed or not returning() then return false end
	if not available() then
		lock_train(train.entity)
		send_alert_refueler_of_train_broken(map_data, train.entity)
		return false
	end
	train.status, train.refueler_id = STATUS_TO_F, best.f_id
	best.refueler.trains_total = best.refueler.trains_total + 1
	color_train_by_stop(train.entity, best.f_stop)
	interface_raise_train_status_changed(train_id, STATUS_R, STATUS_TO_F)
	return true
end
