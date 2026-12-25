if not settings.startup['bobmods-power-nuclear'].value then return end
local tiers = require('prototypes.nuclear-series')
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local recipes = {}
for tier = 2, #tiers do
  local spec = tiers[tier]
  recipes[#recipes + 1] = {
    type = 'recipe', name = spec.name, energy_required = spec.time, enabled = false,
    ingredients = {item(tiers[tier - 1].name, 1), item('concrete', 500), item('steel-plate', 500),
      item('processing-unit', 500), item('copper-plate', 500)},
    results = {item(spec.name, 1)}, requester_paste_multiplier = 1,
  }
end
data:extend(recipes)
