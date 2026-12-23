local simple = require("layouts.simple")
local compact = require("layouts.compact")

---@class LogisticsLayout : CompactLayout
local layout = table.deepcopy(compact)

layout.name = "logistics"
layout.translation = {"", "[entity=passive-provider-chest] ", {"mpp.settings_layout_choice_logistics"}}

layout.restrictions.belt_available = false
layout.restrictions.belt_merging_available = false
layout.restrictions.belt_planner_available = false
layout.restrictions.pole_zero_gap = false
layout.restrictions.logistics_available = true
layout.restrictions.lane_filling_info_available = false

layout.do_power_pole_joiners = true

---@param self LogisticsLayout
---@param state SimpleState
function layout.prepare_chests(state)
	local grid, offsets = state.grid, state.miner.output_rotated
	local chests, occupied = List(), {}
	state.builder_belts = chests
	-- Two drills can share a drop tile, including across staggered rows.
	for _, drill in ipairs(state.best_attempt.miners) do
		local offset = offsets[drill.direction]
		local x, y = drill.x + offset.x, drill.y + offset.y
		local row = occupied[y] or {}
		if not row[x] then
			occupied[y], row[x] = row, true
			chests:push{
				name=state.logistics_choice, quality=state.logistics_quality_choice,
				thing="belt", grid_x=x, grid_y=y,
			}
			grid:build_thing_simple(x, y, "belt")
		end
	end
end

function layout:prepare_belt_layout(state)
	local M, P = state.miner, state.pole
	layout.prepare_chests(state)
	
	if (
		self.do_power_pole_joiners
		and state.pole_choice ~= "none"
		and state.pole_choice ~= "zero_gap"
		and P and state.power_grid
		and M.size * 2 + 1 >= math.floor(P.wire)
		and M.size < (P.wire - 1) * 2
		and state.power_grid:get_y_gap() < P.wire * 2
	) then
		return "prepare_power_pole_joiners"
	end
	
	return "expensive_deconstruct"
end

function layout:prepare_power_pole_joiners(state)
	simple.prepare_power_pole_joiners(self, state)
	return "expensive_deconstruct"
end

---@param self SimpleLayout
---@param state SimpleState
---@return CallbackState
function layout:finish(state)
	if state.print_placement_info_choice and state.player.valid then
		state.player.print({"mpp.msg_print_info_miner_placement_no_lanes", #state.best_attempt.miners, #state.resource_tiles})
	end
	return false
end

return layout
