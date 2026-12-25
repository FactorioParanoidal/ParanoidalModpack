if not settings.startup['bobmods-power-heatsources'].value then return end
local material = require('prototypes.recipe.materials')
-- Bob's Assembly is not a required dependency. Resolve the optional source
-- after all mods have registered items, not from its setting in data.lua.
local alternate = 'bob-fluid-reactor-from-fluid-furnace'
local furnace = settings.startup['bobmods-assembly-oilfurnaces']
if furnace and furnace.value and data.raw.item['bob-fluid-furnace'] and data.raw.item['bob-fluid-reactor']
    and data.raw.technology['bob-burner-reactor-1'] and not data.raw.recipe[alternate] then
  data:extend({{
    type = 'recipe', name = alternate, localised_name = {'entity-name.bob-fluid-reactor'},
    energy_required = 2, enabled = false,
    ingredients = {
      {type = 'item', name = 'bob-fluid-furnace', amount = 1},
      {type = 'item', name = 'heat-pipe', amount = 8},
      {type = 'item', name = 'steel-plate', amount = 6},
      {type = 'item', name = 'pipe', amount = 3},
    },
    results = {{type = 'item', name = 'bob-fluid-reactor', amount = 1}},
  }})
  bobmods.lib.tech.add_recipe_unlock('bob-burner-reactor-1', alternate)
  material.replace(alternate, 'pipe', 'bob-steel-pipe')
end
material.replace('bob-fluid-reactor', 'pipe', 'bob-steel-pipe')
for _, name in ipairs({'bob-burner-reactor-2', 'bob-fluid-reactor-2'}) do
  material.replace(name, 'steel-plate', 'bob-nickel-plate', 'bob-nickel-processing', 'bob-burner-reactor-2')
end
material.replace('bob-fluid-reactor-2', 'pipe', 'bob-aluminium-pipe', 'bob-aluminium-processing', 'bob-burner-reactor-2')
