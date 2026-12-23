local mpp_util = require("mpp.mpp_util")

---@class Layout
local layout = {}

layout.name = "Base"
layout.translation = {"mpp.settings_layout_choice_base"}

---@diagnostic disable-next-line: missing-fields
layout.defaults = {}
layout.defaults.miner = "electric-mining-drill"
layout.defaults.belt = "transport-belt"
layout.defaults.pole = "medium-electric-pole"
layout.defaults.logistics = "logistic-chest-passive-provider"
layout.defaults.pipe = "pipe"

---@diagnostic disable-next-line: missing-fields
layout.restrictions = {}
layout.restrictions.miner_available = true
layout.restrictions.miner_size = {0, 10e3}
layout.restrictions.miner_radius = {0, 10e3}
layout.restrictions.belt_available = true
layout.restrictions.uses_underground_belts = false
layout.restrictions.belt_underground_length = 0
layout.restrictions.pole_available = true
layout.restrictions.pole_omittable = true
layout.restrictions.pole_zero_gap = false
layout.restrictions.pole_width = {1, 1}
layout.restrictions.pole_length = {5, 10e3}
layout.restrictions.pole_supply_area = {2.5, 10e3}
layout.restrictions.lamp_available = true
layout.restrictions.coverage_tuning = false
layout.restrictions.logistics_available = false
layout.restrictions.landfill_omit_available = true
layout.restrictions.start_alignment_tuning = false
layout.restrictions.deconstruction_omit_available = true
layout.restrictions.module_available = false
layout.restrictions.pipe_available = false
layout.restrictions.placement_info_available = false
layout.restrictions.lane_filling_info_available = false
layout.restrictions.belt_merging_available = false
layout.restrictions.belt_planner_available = false

---@diagnostic disable-next-line: missing-fields
layout.belt_merging_strategies = {}
layout.belt_merging_strategies.back_merging = true
layout.belt_merging_strategies.side_merging_front = true
layout.belt_merging_strategies.side_merging_back = true
layout.belts_and_power_inline = false
layout.do_power_pole_joiners = false

--- Called from script.on_load
--- ONLY FOR SETMETATABLE USE
---@param self Layout
---@param state State
function layout:on_load(state) end

---@param proto MinerStruct
function layout:restriction_miner(proto)
	return true
end

--- Validate the selection
---@param self Layout
---@param state State
function layout:validate(state)
	local drill = prototypes.entity[state.miner_choice]
	if not drill or drill.type ~= "mining-drill" or not drill.vector_to_place_result then
		return nil, {"mpp.msg_miner_err_3"}
	end
	if self.restrictions.belt_available then
		local belt = prototypes.entity[state.belt_choice]
		if not belt or belt.type ~= "transport-belt" then return nil, {"mpp.msg_missing_belt"} end
		-- Saved selections bypass the GUI's underground-belt filter.
		if self.restrictions.uses_underground_belts and not mpp_util.belt_struct(belt.name).related_underground_belt then
			return nil, {"mpp.msg_missing_belt"}
		end
	end
	if state.module_choice ~= "none" then
		local item = prototypes.item[state.module_choice]
		if not item or item.type ~= "module" then state.module_choice = "none" end
	end
	return true
end

---Layout-specific state initialisation
---@param self Layout
---@param state State
function layout:initialize(state)
	state.miner = mpp_util.miner_struct(state.miner_choice, false, state.miner_quality_choice)
	state.pole = mpp_util.pole_struct(state.pole_choice, state.pole_quality_choice)
	if self.restrictions.belt_available then
		state.belt = mpp_util.belt_struct(state.belt_choice)
	end
end

---Starting step
---@param self Layout
---@param state State
---@return CallbackState
function layout:start(state)
	return false
end

---Probably too much indirection at this point
---@param self Layout
---@param state State
function layout:tick(state)
	state.tick = state.tick + 1
	return self[state._callback](self, state)
end

---@param self Layout
---@param state State
function layout:deconstruct_previous_ghosts(state)
	-- Old queues can still name this callback. Only placement.clear retires
	-- the previous plan, after a usable replacement has been calculated.
	return "initialize_grid"
end

return layout
