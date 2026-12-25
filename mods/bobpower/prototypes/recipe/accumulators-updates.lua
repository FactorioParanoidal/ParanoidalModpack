if not settings.startup['bobmods-power-accumulators'].value then return end
local material = require('prototypes.recipe.materials')
local titanium = data.raw.item['bob-titanium-plate'] ~= nil
local frame = titanium and 'bob-titanium-plate' or 'bob-aluminium-plate'
local research = titanium and 'bob-titanium-processing' or 'bob-aluminium-processing'
local battery = data.raw.item['bob-battery-3'] and 'bob-battery-3' or 'bob-battery-2'
local second, third = 'bob-electric-energy-accumulators-2', 'bob-electric-energy-accumulators-3'
for _, variant in ipairs({'large', 'fast', 'slow'}) do
  local stem = 'bob-' .. variant .. '-accumulator-'
  material.replace(stem .. '2', 'battery', 'bob-battery-2', 'bob-battery-2', second)
  material.replace(stem .. '3', 'steel-plate', frame, research, third)
  -- Tier II normally supplies the fallback battery prerequisite already.
  material.replace(stem .. '3', 'battery', battery, battery == 'bob-battery-3' and battery or nil, third)
end
if data.raw.recipe.accumulator then
  material.add('accumulator', 'electronic-circuit', 2)
  bobmods.lib.recipe.set_ingredient('accumulator', {type = 'item', name = 'battery', amount = 10})
end
