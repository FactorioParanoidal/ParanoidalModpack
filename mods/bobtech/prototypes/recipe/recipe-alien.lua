local packs = require("prototypes.alien-packs")
if not packs[1] then return end

local function component(name, amount)
  return {type = "item", name = name, amount = amount}
end

local recipes = {{
  type = "recipe", name = "bob-science-pack-gold", enabled = false, energy_required = 30,
  ingredients = {
    component("automation-science-pack", 1), component("logistic-science-pack", 1),
    component("chemical-science-pack", 1), component("military-science-pack", 1),
  },
  results = {component("bob-science-pack-gold", 1)},
}}
for _, pack in ipairs(packs) do
  recipes[#recipes + 1] = {
    type = "recipe", name = pack.name, enabled = false, energy_required = 12,
    ingredients = {component(pack.artifact, 1)}, results = {component(pack.name, 10)},
    allow_productivity = true,
  }
end
recipes[#recipes + 1] = {
  type = "recipe", name = "bob-lab-alien", enabled = false, energy_required = 15,
  ingredients = {
    component("lab", 1), component("bob-alien-artifact", 10),
    component("bob-alien-artifact-blue", 5), component("bob-alien-artifact-orange", 5),
  },
  results = {component("bob-lab-alien", 1)},
}
data:extend(recipes)
