local catalog = require("prototypes.recipe.families")
if not catalog.merged[1] then return end
local function component(key, amount)
  return catalog.item(catalog.by_key[key].modules[5], amount)
end
local variants = {[2] = "productivity", [3] = "quality"}
local recipes = {}
for index, name in ipairs(catalog.merged) do
  local inputs = {component("speed", 2)}
  if variants[index] then inputs[#inputs + 1] = component(variants[index], 2) end
  inputs[#inputs + 1] = component("efficiency", 6)
  inputs[#inputs + 1] = component("pollution-clean", 4)
  inputs[#inputs + 1] = catalog.item("bob-module-case", 1)
  recipes[index] = {
    type = "recipe", name = name, enabled = false, energy_required = 30,
    ingredients = inputs, results = {catalog.item(name, 1)},
  }
end
data:extend(recipes)
