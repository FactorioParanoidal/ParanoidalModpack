if not settings.startup['bobmods-power-nuclear'].value then return end
local tiers = require('prototypes.nuclear-series')
local material = require('prototypes.recipe.materials')
local recipes = bobmods.lib.recipe
for tier, spec in ipairs(tiers) do
  local name, owner, pipe = spec.name, spec.technology, spec.pipe.name
  if material.exchange(name, 'copper-plate', pipe, 25, pipe, owner) then
    recipes.set_ingredient(name, {type = 'item', name = 'steel-plate', amount = 250})
  elseif tier == 2 and not data.raw.item[pipe] then
    material.replace(name, 'copper-plate', 'bob-brass-alloy', 'bob-brass-processing', owner)
  elseif tier == 3 and not data.raw.item[pipe] then
    material.replace(name, 'copper-plate', 'bob-copper-tungsten-alloy', 'bob-tungsten-processing', owner)
  end
  if tier == 2 then
    material.replace(name, 'steel-plate', 'bob-titanium-plate', 'bob-titanium-processing', owner)
  elseif tier == 3 then
    material.replace(name, 'steel-plate', 'tungsten-carbide', 'bob-tungsten-processing', owner)
    material.replace(name, 'processing-unit', 'bob-advanced-processing-unit', 'bob-advanced-processing-unit', owner)
  end
  if tier > 1 then material.replace(name, 'concrete', 'bob-lead-plate') end
end
