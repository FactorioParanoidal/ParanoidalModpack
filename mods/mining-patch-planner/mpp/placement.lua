-- Layout callbacks return true to resume the same stage. Persist only numeric
-- cursors; closures, entity builders and temporary lists never cross a tick.
local builder = require("mpp.builder")
local util = require("mpp.mpp_util")
local placement = {}
local function quota(state)
	return math.max(1, math.ceil(100 * (state.performance_scaling or 1)))
end

local function active(state)
	return not state.cancelled and state.surface.valid and state.player.valid
		and (not state.force or (state.force.valid and state.player.force == state.force))
end

function placement.batch(state, rows, next_step, emit, cursor)
	if not rows or #rows == 0 then return next_step end
	cursor = cursor or "placement_index"
	local first = state[cursor] or 1
	local last = math.min(#rows, first + quota(state) - 1)
	local create = builder.create_entity_builder(state)
	for i = first, last do
		if not active(state) then return false end
		if emit then emit(create, rows[i]) else create(rows[i]) end
	end
	if last < #rows then state[cursor] = last + 1; return true end
	state[cursor] = nil
	return next_step
end

function placement.miners(state, oriented, next_step)
	local plan = builder.drill_module_plan(state)
	-- The native output vector already contributes this rotation. Compensate
	-- for it rather than rotating a sideways output through another quarter turn.
	local bump = -(state.miner.rotation_bump or 0)
	return placement.batch(state, state.best_attempt.miners, next_step, function(create, miner)
		local direction = oriented and miner.direction or (miner.line % 2 == 1 and defines.direction.south or defines.direction.north)
		create{
			name = state.miner_choice, quality = state.miner_quality_choice, thing = "miner", items = plan,
			grid_x = miner.origin_x, grid_y = miner.origin_y, direction = util.clamped_rotation(direction, bump),
		}
	end)
end

-- Bound the native tile query as well as placement. Older jobs can already have
-- the complete result in fill_tiles; consume that list once without starting over.
function placement.next_fill_window(state)
	local scan = state.fill_scan
	if not scan then
		local c, margin = state.coords, state.miner.area + 1
		local left, top = math.floor(c.x1 - margin), math.floor(c.y1 - margin)
		scan = {left = left, x = left, y = top, right = math.ceil(c.x2 + margin), bottom = math.ceil(c.y2 + margin)}
		state.fill_scan = scan
	end
	local query = {}
	if state.is_space then query.name = "se-space" else query.collision_mask = "water_tile" end
	for _ = 1, math.max(1, math.ceil(8 * (state.performance_scaling or 1))) do
		if scan.y >= scan.bottom then state.fill_scan = nil; return "finish" end
		local right, bottom = math.min(scan.x + 32, scan.right), math.min(scan.y + 32, scan.bottom)
		query.area = {{scan.x, scan.y}, {right, bottom}}
		local tiles = state.surface.find_tiles_filtered(query)
		scan.x = right
		if right == scan.right then scan.x, scan.y = scan.left, bottom end
		if #tiles > 0 then state.fill_tiles = tiles; return end
	end
	return true
end

-- Use one budget across all groups, including the previous plan. A save taken
-- between two batches must not reissue the first batch of deconstruction orders.
function placement.clear(state, groups)
	local left = quota(state)
	local player, surface = state.player, state.surface
	local force = state.force or player.force
	local previous = state._previous_state
	if previous then
		local ghosts = previous._collected_ghosts or {}
		for i = state.previous_ghost_index or 1, #ghosts do
			if not active(state) then return false end
			if left == 0 then state.previous_ghost_index = i; return true end
			left = left - 1
			local ghost = ghosts[i]
			if ghost.valid and ghost.force == force and ghost.surface == surface
				and (ghost.type == "entity-ghost" or ghost.type == "tile-ghost") then
				ghost.order_deconstruction(force, player)
			end
		end
		state.previous_ghost_index, state._previous_state = nil, nil
	end
	if not active(state) then return false end
	local planner = storage.script_inventory[state.deconstruction_choice and 2 or 1]
	local c, dir = state.coords, state.direction_choice
	local first = state.clear_group or 1
	for group = first, #groups do
		local rows = groups[group]
		for i = state.clear_index or 1, #rows do
			if not active(state) then return false end
			if left == 0 then state.clear_group, state.clear_index = group, i; return true end
			left = left - 1
			local obj = rows[i]
			local w = obj.extent_w or obj.radius or 0.5
			local h = obj.extent_h or w
			local x1, y1 = util.revert_ex(c.gx, c.gy, dir, obj.grid_x-w, obj.grid_y-h, c.tw, c.th)
			local x2, y2 = util.revert_ex(c.gx, c.gy, dir, obj.grid_x+w, obj.grid_y+h, c.tw, c.th)
			surface.deconstruct_area{
				force = force, player = player.index, item = planner,
				area = {{math.min(x1, x2), math.min(y1, y2)}, {math.max(x1, x2), math.max(y1, y2)}},
			}
		end
		state.clear_index = nil
	end
	state.clear_group = nil
	return "placement_miners"
end
return placement
