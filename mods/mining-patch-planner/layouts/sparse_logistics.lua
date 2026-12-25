local sparse = require("layouts.sparse")
local logistics = require("layouts.logistics")

---@class SparseLogisticsLayout : SparseLayout
local layout = table.deepcopy(sparse)

layout.name = "sparse_logistics"
layout.translation = {"", "[entity=passive-provider-chest] ", {"mpp.settings_layout_choice_sparse_logistics"}}

layout.restrictions.belt_available = false
layout.restrictions.belt_merging_available = false
layout.restrictions.belt_planner_available = false
layout.restrictions.logistics_available = true
layout.restrictions.lane_filling_info_available = false

---@param self SparseLogisticsLayout
---@param state SimpleState
function layout:prepare_belt_layout(state)
	logistics.prepare_chests(state)

	return "prepare_lamp_layout"
end

layout.finish = logistics.finish

return layout
