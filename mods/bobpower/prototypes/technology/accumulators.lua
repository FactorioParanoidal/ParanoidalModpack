if not settings.startup['bobmods-power-accumulators'].value then return end
local electric = require('prototypes.technology.electric')
local series = require('prototypes.accumulator-series')
local parent, additions = 'electric-energy-accumulators', {}
for tier = 2, 3 do
  local name = 'bob-electric-energy-accumulators-' .. tier
  local recipes = {}
  for i, row in ipairs(series) do recipes[i] = series.name(row, tier) end
  additions[#additions + 1] = electric{
    name = name, icon = 'electric-energy-acumulators',
    title = {'', {'?', {'technology-name.electric-energy-accumulators-1'},
      {'technology-name.electric-energy-accumulators'}, {'entity-name.accumulator'}}, ' ' .. tier},
    description = {'technology-description.electric-energy-accumulators'}, recipes = recipes,
    parents = {parent, tier == 2 and 'advanced-circuit' or 'processing-unit',
      tier == 2 and 'chemical-science-pack' or 'production-science-pack'},
    count = tier == 2 and 200 or 250, packs = tier + 1, order = 'c-e-a-' .. tier,
  }
  parent = name
end
data:extend(additions)
