if not settings.startup["bobmods-power-steam"].value then return end
local engines = require("prototypes.steam-series").engines
local bills = require("prototypes.recipe.steam-bills")
local item, recipes = bills.item, {}
for tier = 2, #engines do
  local steel, pipe = item("steel-plate", 5), item("pipe", 5)
  local inputs = {item(engines[tier - 1]), pipe, steel, item("iron-gear-wheel", 5)}
  if tier == 2 then inputs[2], inputs[3] = steel, pipe end
  recipes[#recipes + 1] = bills.recipe(engines[tier], inputs)
end
data:extend(recipes)
