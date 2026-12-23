local series = require("prototypes.fluid-series")
local bills = require("prototypes.recipe.steam-bills")
local item = bills.item
local recipes = {}
for tier, spec in ipairs(series) do
  local previous = series[tier - 1]
  local inputs = {previous and item(previous.name) or item("iron-gear-wheel", 10)}
  if tier > 2 then inputs[#inputs + 1] = item(previous.electronics, 5) end
  inputs[#inputs + 1] = item("iron-plate", 5)
  inputs[#inputs + 1] = item("steel-plate", 10)
  inputs[#inputs + 1] = previous and item("iron-gear-wheel", 10) or item("pipe", 5)
  if tier == 2 then inputs[#inputs + 1] = item(previous.electronics, 5) end
  recipes[tier] = bills.recipe(spec.name, inputs, 2)
end
if #recipes > 0 then data:extend(recipes) end
