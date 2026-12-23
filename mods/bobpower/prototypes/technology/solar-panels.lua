if not settings.startup['bobmods-power-solar'].value then return end
local electric = require('prototypes.technology.electric')
local panels = require('prototypes.solar-series')
local additions = {}
for tier = 2, 3 do
  local recipes = {}
  for size = 1, #panels.areas do recipes[size] = panels.name(tier, size) end
  additions[#additions + 1] = electric{
    name = panels.owner(tier), icon = 'solar-energy',
    title = {'', {'technology-name.solar-energy'}, ' ' .. tier}, description = {'technology-description.solar-energy'},
    recipes = recipes, parents = {panels.owner(tier - 1), panels.circuits[tier],
      tier == 2 and 'chemical-science-pack' or 'production-science-pack'},
    count = 250, packs = tier + 1, order = tier == 2 and 'a-h-c-b' or 'a-h-c-c',
  }
end
data:extend(additions)
