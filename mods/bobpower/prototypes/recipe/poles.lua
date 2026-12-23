if not settings.startup['bobmods-power-poles'].value then return end
local poles = require('prototypes.pole-series')
local function part(name, amount) return {type = 'item', name = name, amount = amount} end
local recipes = {}
for _, row in ipairs(poles) do
  for i = 1, #row.levels do
    local name = poles.name(row, i + 1)
    local inputs = {part(poles.name(row, i), 1)}
    if row.circuits then inputs[#inputs + 1] = part(row.circuits[i], 5) end
    inputs[#inputs + 1] = part('steel-plate', row.steel)
    inputs[#inputs + 1] = part('copper-plate', row.copper)
    recipes[#recipes + 1] = {type = 'recipe', name = name, enabled = false,
      ingredients = inputs, results = {part(name, 1)}}
  end
end
data:extend(recipes)
if mods['space-age'] then
  for _, recipe in ipairs(recipes) do bobmods.lib.recipe.add_additional_category(recipe.name, 'electromagnetics') end
end
