-- Rail topology invalidation for station and refueler auto-layouts.
local M = {}
local front, back = defines.rail_direction.front, defines.rail_direction.back
local connections = {}
for _, direction in ipairs({front, back}) do
	for _, turn in ipairs({"left", "straight", "right"}) do
		connections[#connections + 1] = {rail_direction = direction,
			rail_connection_direction = defines.rail_connection_direction[turn]}
	end
end

local rail_types = {}
for _, prototype in pairs(prototypes.get_entity_filtered({{filter = "rail"}})) do
	rail_types[prototype.type] = true
end

function M.is_rail(entity)
	return rail_types[entity.type]
end

function M.collect_stops(rail, stops)
	local a, b = rail.get_rail_segment_stop(front), rail.get_rail_segment_stop(back)
	if a and a.valid then stops[a.unit_number] = true end
	if b and b.valid then stops[b.unit_number] = true end
end

local function collect_adjacent(rail, adjacent)
	for _, connection in ipairs(connections) do
		local neighbor = rail.get_connected_rail(connection)
		if neighbor and neighbor.valid then adjacent[neighbor.unit_number] = neighbor end
	end
end

local function get_changes(map_data, tick)
	local pending = map_data.rail_layout_changes
	if not pending then
		pending = {}
		map_data.rail_layout_changes = pending
	end
	local changes = pending[tick]
	if not changes then
		changes = {built = {}, removed = {}}
		pending[tick] = changes
	end
	return changes
end

function M.built(map_data, rail, tick)
	if not (next(map_data.stations) or next(map_data.refuelers)) then return end
	get_changes(map_data, tick).built[rail.unit_number] = rail
end

function M.removing(map_data, rail, tick)
	if not (next(map_data.stations) or next(map_data.refuelers)) then return end
	local removed = get_changes(map_data, tick).removed
	local unit = rail.unit_number
	if removed[unit] then return end
	local adjacent, stops = {}, {}
	collect_adjacent(rail, adjacent)
	M.collect_stops(rail, stops)
	for _, neighbor in pairs(adjacent) do M.collect_stops(neighbor, stops) end
	removed[unit] = {rail = rail, adjacent = adjacent, stops = stops}
end

function M.flush(map_data, tick, update_stop)
	local pending = map_data.rail_layout_changes
	if not pending then return end
	local affected, changed
	for at, changes in pairs(pending) do
		if at < tick then
			pending[at] = nil
			affected = affected or {}
			changed = changed or {}
			for unit, rail in pairs(changes.built) do
				if rail.valid then
					changed[unit] = rail
					collect_adjacent(rail, changed)
				end
			end
			for _, record in pairs(changes.removed) do
				-- A pre-mine event can fire without the rail being taken out.
				if not record.rail.valid then
					for id in pairs(record.stops) do affected[id] = true end
					for unit, rail in pairs(record.adjacent) do changed[unit] = rail end
				end
			end
		end
	end
	if not next(pending) then map_data.rail_layout_changes = nil end
	if not changed then return end
	for _, rail in pairs(changed) do
		if rail.valid then M.collect_stops(rail, affected) end
	end
	for id in pairs(affected) do update_stop(map_data, id) end
end

return M
