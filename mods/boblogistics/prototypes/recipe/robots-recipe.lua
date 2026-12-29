local R = require("prototypes.robot-series")
local recipes = {}
-- Parts, frames and power sources are selected from the full provider set
-- in data-updates. Keep an independent empty bill for every robot until then.
for _, kind in ipairs(R.kinds) do
  for tier = 2, 5 do recipes[#recipes + 1] = R.recipe(R.robot(kind, tier), {}) end
end
data:extend(recipes)
