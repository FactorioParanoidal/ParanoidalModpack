-- Publish the complete bills in data.lua, before Recycler generates reverse recipes.
local tiers = require("prototypes.tiers")
local function ingredients(tier)
  local inputs = {}
  if tier.previous then inputs[1] = {type = "item", name = tier.previous, amount = 1} end
  for _, part in ipairs(tier.parts) do
    inputs[#inputs + 1] = {type = "item", name = part[1], amount = part[2]}
  end
  return inputs
end

local recipes = {}
for index, tier in ipairs(tiers.early) do
  recipes[index] = {
    type = "recipe", name = tier.name, enabled = tier.research == nil, energy_required = 3,
    ingredients = ingredients(tier), results = {{type = "item", name = tier.name, amount = 1}},
  }
end
data:extend(recipes)
-- Keep the native crafting time, enabled state, products and technology ID.
data.raw.recipe[tiers.final.name].ingredients = ingredients(tiers.final)
