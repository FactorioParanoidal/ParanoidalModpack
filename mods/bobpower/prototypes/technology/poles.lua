if not settings.startup['bobmods-power-poles'].value then return end
local poles = require('prototypes.pole-series')
local electric = require('prototypes.technology.electric')
local additions = {}
for distribution = 1, 2 do
  local station = distribution == 2
  local base = 'electric-energy-distribution-' .. distribution
  local stem = station and 'bob-electric-substation-' or 'bob-electric-pole-'
  local parent = base
  for tier = 2, 4 do
    local recipes = {}
    for _, row in ipairs(poles) do
      if (row.base == 'substation') == station then recipes[#recipes + 1] = poles.name(row, tier) end
    end
    local parents = {parent}
    if tier == 4 then parents[2] = 'production-science-pack'
    elseif tier == 3 then parents[2] = station and 'processing-unit' or 'chemical-science-pack'
    elseif station then parents[2] = 'advanced-circuit' end
    local name = stem .. tier
    additions[#additions + 1] = electric{
      name = name, icon = base, parents = parents, recipes = recipes,
      count = (station and 200 or 50) + tier * 50, seconds = station and 45 or 30,
      packs = station and math.max(3, tier) or tier, order = (station and 'c-e-c-' or 'c-e-b-') .. tier,
    }
    parent = name
  end
end
data:extend(additions)
