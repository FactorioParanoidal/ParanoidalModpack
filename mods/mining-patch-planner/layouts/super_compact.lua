
local common = require("layouts.common")
local simple = require("layouts.simple")
local mpp_util = require("mpp.mpp_util")
local placement = require("mpp.placement")

local table_insert = table.insert
local floor, ceil = math.floor, math.ceil
local min, max, mina, maxa = math.min, math.max, math.mina, math.maxa
local EAST, NORTH, SOUTH, WEST = mpp_util.directions()

---@class SuperCompactLayout : SimpleLayout
local layout = table.deepcopy(simple)

layout.name = "super_compact"
layout.translation = {"", "[entity=underground-belt] ", {"mpp.settings_layout_choice_super_compact"}}

layout.restrictions.miner_size = {3, 3}
layout.restrictions.miner_radius = {1, 20}
layout.restrictions.uses_underground_belts = true
layout.restrictions.pole_omittable = true
layout.restrictions.pole_width = {1, 1}
layout.restrictions.pole_length = {5, 10e3}
layout.restrictions.pole_supply_area = {2.5, 10e3}
layout.restrictions.pole_zero_gap = false
layout.restrictions.coverage_tuning = true
layout.restrictions.lamp_available = false
layout.restrictions.module_available = true
layout.restrictions.pipe_available = false

layout.do_power_pole_joiners = false

---@class SuperCompactState : SimpleState
---@field miner_bounds any

-- Validate the selection
---@param self SuperCompactLayout
---@param state SuperCompactState
function layout:validate(state)
	return simple.validate(self, state)
end

---@param self SuperCompactLayout
---@param proto MinerStruct
function layout:restriction_miner(proto)
	return proto.symmetric
end

---@param self SuperCompactLayout
---@param state SuperCompactState
---@return PlacementAttempt?
function layout:_placement_attempt(state, attempt, budget)
	local grid, m, c = state.grid, state.miner, state.coords
	local sx, sy, size = attempt[1], attempt[2], m.size
	local result = attempt.partial or {
		sx=sx, sy=sy, bx=c.extent_x2+sx, by=c.extent_y2+sy,
		b2x=c.extent_x1+sx, b2y=c.extent_y1+sy,
		miners={}, postponed={}, lane_layout={}, heuristics=common.init_heuristic_values(),
	}
	-- Preserve stagger-major scan order, including two passes sharing one lane.
	local offsets = {
		{0, -2, SOUTH, 1}, {3, 0, EAST, 1}, {0, 2, NORTH, 2},
		{size, size, SOUTH, 3}, {3-size, size+2, EAST, 3}, {size, size+4, NORTH, 4},
	}
	local heuristic = self:_get_miner_placement_heuristic(state)
	local cap, spent = max(1, floor(budget or 12345 * state.performance_scaling)), 0
	local row, column = attempt.scan_row or 0, attempt.scan_column or 1
	for pass = attempt.scan_pass or 1, #offsets do
		local step = offsets[pass]
		local dy = size * 3 + 1
		for y = 1 + sy + step[2] + row * dy, c.th + 2, dy do
			local line = step[4] + row * 4
			local lanes = result.lane_layout
			if not lanes[line] then lanes[line] = {y=y, row_index=line} end
			for x = 1 + sx + step[1] + (column - 1) * size * 2, c.tw + 2, size * 2 do
				if spent >= cap then
					attempt.partial, attempt.scan_pass, attempt.scan_row, attempt.scan_column = result, pass, row, column
					return nil
				end
				spent = spent + 1
				local tile = grid:get_tile(x, y)
				if tile and not tile.forbidden and tile.neighbors_outer > 0 then
					local drill = {x=x, y=y, origin_x=x+m.x, origin_y=y+m.y, tile=tile,
						direction=step[3], stagger=step[4], line=line, column=column}
					if heuristic(tile) then
						result.miners[#result.miners+1] = drill
						common.add_heuristic_values(result.heuristics, m, tile)
						result.bx, result.by = min(result.bx, x-1), min(result.by, y-1)
						result.b2x, result.b2y = max(result.b2x, x+size-1), max(result.b2y, y+size-1)
					else
						result.postponed[#result.postponed+1] = drill
					end
				end
				column = column + 1
			end
			row, column = row + 1, 1
		end
		row = 0
	end
	attempt.partial, attempt.scan_pass, attempt.scan_row, attempt.scan_column = nil, nil, nil, nil
	common.finalize_heuristic_values(result, result.heuristics, c)
	result.price = max(result.price, spent)
	return result
end

---Sets proper throughput calculations on a belt
---@param self Layout
---@param state State
---@param belt BaseBeltSpecification
---@param direction defines.direction.west | defines.direction.east | nil
---@return number, number
function layout:_calculate_belt_throughput(state, belt, direction)
	if not state.belt then return 0, 0 end -- logistics uses lane positions only
	local belt_speed = state.belt.speed
	local multiplier = common.get_mining_drill_production_from_state(state)
	local lane1, lane2 = belt.lane1, belt.lane2
	
	local dirs =  {[NORTH]=0, [EAST]=0, [SOUTH]=0, [WEST]=0}
	---@param lane MinerPlacement[]
	local function sum_miner_directions(lane)
		for _, drill in ipairs(lane or {}) do
			dirs[drill.direction] = dirs[drill.direction] + 1
		end
	end
	sum_miner_directions(lane1)
	sum_miner_directions(lane2)
	if direction == WEST then
		return (dirs[SOUTH]) * multiplier / belt_speed, (dirs[NORTH] + dirs[EAST]) * multiplier / belt_speed
	else
		return (dirs[SOUTH] + dirs[EAST]) * multiplier / belt_speed, (dirs[NORTH]) * multiplier / belt_speed
	end
end

---@param self SuperCompactLayout
---@param state SuperCompactState
---@return List<BaseBeltSpecification>
function layout:_process_mining_drill_lanes(state)
	local m = state.miner
	local m_size = m.size
	local attempt = state.best_attempt
	local output_positions = m.output_rotated
	local miner_lanes = attempt.lane_layout

	for _, miner in pairs(attempt.miners) do
		---@cast miner MinerPlacement
		local current_lane = miner_lanes[miner.line]
		if not current_lane then
			current_lane = {}
			miner_lanes[miner.line] = current_lane
		end
		table_insert(current_lane, miner)
	end

	---@type table<number, MinerPlacement[]>
	local miner_lanes = attempt.lane_layout
	local miner_lane_count = 0 -- highest index of a lane, because using # won't do the job if a lane is missing
	for _, lane in pairs(miner_lanes) do
		miner_lane_count = max(miner_lane_count, lane.row_index)
	end

	---@param lane MinerPlacement[]
	---@return number?
	local function get_lane_start(lane, out_x) if lane and lane[1] then return lane[1].x + out_x end end

	local belts = List() --[[@as List<BaseBeltSpecification>]]
	for i = 1, miner_lane_count, 2 do
		local x_default = attempt.sx + 1
		local lane1 = miner_lanes[i]
		local lane2 = miner_lanes[i+1]
		
		local y = attempt.sy + 2 + (m.size + 2) * floor(i/2)

		if (not lane1 or #lane1 == 0) and (not lane2 or #lane2 == 0) then
			belts:push{
				index=ceil(i/2),
				x1=x_default,
				x2=x_default,
				x_start=x_default,
				x_entry=x_default,
				x_end=x_default,
				y=y,
				has_drills=false,
				is_output=false,
				lane1=lane1,
				lane2=lane2,
				throughput1=0,
				throughput2=0,
				merged_throughput1=0,
				merged_throughput2=0,
			}
			goto continue
		end

		---@param drill MinerPlacement
		local function get_output_position(drill)
			return drill.x + output_positions[drill.direction].x
		end
		
		---@param lane MinerPlacement[]
		local function get_x_positions(lane)
			local x1, x2, x_end
			if not lane or #lane == 0 then
				return
			elseif lane[1] then
				local drill = lane[1]
				local x = get_output_position(drill)
				x1, x2, x_end = x, x, drill.x + m_size - 1
			end
			for _, drill in ipairs(lane) do
				x1 = mina(x1, get_output_position(drill))
				x2 = maxa(x2, get_output_position(drill))
				x_end = maxa(x_end, x2, drill.x + m_size - 1)
			end
			return x1, x2, x_end
		end
		
		local x1_1, x2_1, x_end_1 = get_x_positions(lane1)
		local x1_2, x2_2, x_end_2 = get_x_positions(lane2)
		local x1 = mina(x1_1, x1_2)
		local x2 = maxa(x2_1, x2_2)
		local x_end = maxa(x_end_1, x_end_2, x2)
		local x_entry = mina(get_lane_start(lane1, 0), get_lane_start(lane2, 0)) --[[@as number]]
		
		local belt = {
			index=ceil(i/2),
			x1=x1,
			x2=x2,
			y=y,
			lane1=lane1,
			lane2=lane2,
			has_drills = true,
			is_output = true,
			x_start = attempt.sx,
			x_entry = x_entry,
			x_end = max(x2, x_end),
			throughput1 = 0,
			throughput2 = 0,
			merged_throughput1 = 0,
			merged_throughput2 = 0,
		}
		
		local throughput1, throughput2 = self:_calculate_belt_throughput(state, belt, EAST)
		belt.throughput1, belt.throughput2 = throughput1, throughput2
		belt.merged_throughput1, belt.merged_throughput2 = throughput1, throughput2
		
		belts:push(belt)

		::continue::
	end
	
	for i = #belts, 1, -1 do
		local belt = belts[i]
		if belt.has_drills ~= true then
			belts[i] = nil
		else
			break
		end
	end
	
	return belts
end

---@param self SuperCompactLayout
---@param state SuperCompactState
---@return CallbackState
function layout:prepare_miner_layout(state)
	local grid = state.grid
	local M = state.miner

	local builder_miners = {}
	state.builder_miners = builder_miners

	for _, miner in ipairs(state.best_attempt.miners) do
		grid:build_miner(miner.x, miner.y, state.miner.size-1)

		-- used for deconstruction, not ghost placement
		builder_miners[#builder_miners+1] = {
			thing="miner",
			extent_=state.miner.size,
			grid_x = miner.origin_x,
			grid_y = miner.origin_y,
			radius = M.size / 2,
		}

		--[[ debug visualisation - miner placement
		local color = {1, 0, 0}
		if miner.direction == "west" then
			color = {0, 1, 0}
		elseif miner.direction == "north" then
			color = {0, 0, 1}
		end
		local rect_color = miner.stagger == 1 and {1, 1, 1} or {0, 0, 0}
		local off = state.miner.size / 2 - 0.1

		local tx, ty = coord_revert[DIR](center.x, center.y, c.tw, c.th)
		rendering.draw_rectangle{
			surface = state.surface,
			filled = false,
			--color = miner.postponed and {1, 0, 0} or {0, 1, 0},
			color = rect_color,
			width = 3,
			--target = {c.x1 + x, c.y1 + y},
			left_top = {c.gx+tx-off, c.gy + ty - off},
			right_bottom = {c.gx+tx+off, c.gy + ty + off},
		}

		rendering.draw_text{
			surface=state.surface,
			color=color,
			text=miner_dir,
			target=mpp_revert(c.gx, c.gy, DIR, center.x, center.y, c.tw, c.th),
			vertical_alignment = "top",
			alignment = "center",
		}

		rendering.draw_text{
			surface=state.surface,
			color={1, 1, 1},
			text=miner.line * 2 + miner.stagger - 2,
			target={c.gx + tx, c.gy + ty},
			vertical_alignment = "bottom",
			alignment = "center",
		}

		--]]
	end

	local belts = self:_process_mining_drill_lanes(state)
	state.belts = belts
	state.belt_count = #belts

	return "prepare_pole_layout"
end

---@param self SuperCompactLayout
---@param state SuperCompactState
---@return CallbackState
function layout:prepare_pole_layout(state)
	local next_step ="prepare_belt_layout"
	local G = state.grid
	local size = state.miner.size
	local pole_choice = state.pole_choice
	local pole_quality = state.pole_quality_choice
	
	---@type List<PowerPoleGhostSpecification>
	local builder_power_poles = List()
	state.builder_power_poles = builder_power_poles
	
	local belt_start_adjust = 0
	
	for i, belt in ipairs(state.belts) do
		local y = belt.y
		local index_x = 1
		local x_start = belt.x_start + (belt.index % 2) * 3
		for x = x_start, belt.x_end, size * 2 do
			local miner1 = G:get_tile(x, y-1)
			local miner2 = G:get_tile(x, y+1)
			local miner3 = G:get_tile(x+1, y)
			
			local built = (miner1 and miner1.built_thing) or (miner2 and miner2.built_thing) or (miner3 and miner3.built_thing)
			
			if built then
				if x == belt.x_start then
					belt_start_adjust = min(belt_start_adjust, -1)
				end
				
				if pole_choice ~= "none" then
					builder_power_poles:push{
						name=pole_choice,
						quality=pole_quality,
						thing = "pole",
						grid_x = x,
						grid_y = y,
						no_light = true,
						ix = index_x, iy = i,
					}
				end
				G:build_thing_simple(x, y, "pole")
			end
			
			index_x = index_x + 1
		end
	end
	
	state.belt_start_adjust = belt_start_adjust
	
	return next_step
end

---Determine and set merge strategies
---@param self SuperCompactLayout
---@param source BaseBeltSpecification
---@param target BaseBeltSpecification
---@param direction defines.direction.north | defines.direction.south
function layout:_apply_belt_merge_strategy(state, source, target, direction)
	local source_t1, source_t2 = source.throughput1, source.throughput2
	local source_total = source_t1 + source_t2
	local target_t1, target_t2 = target.merged_throughput1, target.merged_throughput2
	local target_total = target_t1 + target_t2
	local source_west1, source_west2 = self:_calculate_belt_throughput(state, source, WEST)
	
	if (
		source.has_drills ~= true
		or target.has_drills ~= true
		or source.merge_direction
		or source.merge_strategy
		or target.merge_strategy
		or source_total > target_total
	) then
		return
	elseif source_total <= target_total and (source_west1 + target_t2) <= 1 and (source_west2 + target_t1) <= 1 then
		source.merge_target = target
		source.merge_direction = direction
		source.is_output = false
		source.merge_strategy = "back-merge"
		source.unmerged1, source.unmerged2 = source_t1, source_t2
		source.throughput1, source.throughput2 = source_west1, source_west2
		source.merged_throughput1, source.merged_throughput2 = source_west1, source_west2
		source_t1, source_t2 = source.throughput1, source.throughput2
		target.merge_strategy = "target"
		target.merge_slave = true
		target.merged_throughput2 = target_t2 + source_t1
		target.merged_throughput1 = target_t1 + source_t2
	end
	-- This layout only builds interleaved return bends. When a bend is too
	-- full, both physical belts also remain separate in the output estimates.
end

---@param self SuperCompactLayout
---@param state SuperCompactState
function layout:prepare_belt_layout(state)
	local belts = state.belts
	local belt_count = #belts
	for _, belt in pairs(belts) do
		belt.x_start = belt.x_start + state.belt_start_adjust
	end
	
	local belt_env, builder_belts = common.create_belt_building_environment(state)
	
	if state.belt_merge_choice and belt_count > 1 then
		for i = 1, belt_count - 1 do
			self:_apply_belt_merge_strategy(state, belts[i],  belts[i+1], SOUTH)
		end

		for i = belt_count, 2, -1 do
			self:_apply_belt_merge_strategy(state, belts[i], belts[i-1], NORTH)
		end

		for _, belt in ipairs(belts) do
			if belt.has_drills ~= true or belt.merge_slave then
				goto continue
			elseif belt.merge_strategy == "back-merge" then
				belt_env.make_interleaved_back_merge_belt(belt)
			else
				belt_env.make_interleaved_output_belt(belt)
			end
			belt.merge_target = nil

			::continue::
		end
	else
		for i, belt in pairs(belts) do
			if belt.has_drills then
				belt_env.make_interleaved_output_belt(belt)
			end
		end
	end

	if belt_env.blocked then return false end
	state.builder_belts = builder_belts
	common.commit_built_tiles_to_grid(state.grid, builder_belts, "belt")
	
	return "expensive_deconstruct"
end

---@param self SuperCompactLayout
---@param state SuperCompactState
---@return CallbackState
function layout:placement_miners(state)
	return placement.miners(state, true, "placement_belts")
end

return layout
