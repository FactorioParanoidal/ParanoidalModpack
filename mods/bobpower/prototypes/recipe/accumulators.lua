if not settings.startup['bobmods-power-accumulators'].value then return end
local series = require('prototypes.accumulator-series')
local function item(name, amount) return {type = 'item', name = name, amount = amount} end
local recipes = {}
for tier, circuit in ipairs({'electronic-circuit', 'advanced-circuit', 'processing-unit'}) do
  for _, row in ipairs(series) do
    local name = series.name(row, tier)
    if name ~= 'accumulator' then
      local inputs = {}
      if tier > 1 then inputs[1] = item(series.name(row, tier - 1), 1) end
      inputs[#inputs + 1] = item(tier == 1 and 'iron-plate' or 'steel-plate', 2)
      inputs[#inputs + 1] = item(circuit, row.circuits)
      inputs[#inputs + 1] = item('battery', row.batteries)
      recipes[#recipes + 1] = {type = 'recipe', name = name, enabled = false, energy_required = 10,
        ingredients = inputs, results = {item(name, 1)}}
    end
  end
end
data:extend(recipes)
if mods['space-age'] then
  for _, recipe in ipairs(recipes) do bobmods.lib.recipe.add_additional_category(recipe.name, 'electromagnetics') end
end
