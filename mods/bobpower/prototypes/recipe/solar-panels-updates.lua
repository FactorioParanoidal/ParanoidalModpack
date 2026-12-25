if not settings.startup['bobmods-power-solar'].value then return end
local panels = require('prototypes.solar-series')
local material = require('prototypes.recipe.materials')
local wafer = data.raw.item['bob-silicon-wafer'] ~= nil
local silicon = wafer and 'bob-silicon-wafer' or 'bob-silicon-plate'
for size, area in ipairs(panels.areas) do
  local base, second, third = panels.name(1, size), panels.name(2, size), panels.name(3, size)
  material.add(base, 'bob-glass', area)
  -- Upgraded materials replace the *whole* original input, not its name.
  -- This is one plate or two cable units per tile, independent of tier.
  material.exchange(second, 'copper-plate', 'bob-silver-plate', area, 'bob-lead-processing', panels.owner(2))
  material.exchange(second, 'steel-plate', 'bob-aluminium-plate', area, 'bob-aluminium-processing', panels.owner(2))
  material.exchange(second, 'copper-cable', 'bob-tinned-copper-cable', 2 * area)
  material.exchange(third, 'steel-plate', 'bob-titanium-plate', area, 'bob-titanium-processing', panels.owner(3))
  material.exchange(third, 'copper-plate', 'bob-gold-plate', area, 'bob-gold-processing', panels.owner(3))
  material.exchange(third, 'copper-cable', 'bob-gilded-copper-cable', 2 * area, 'bob-advanced-processing-unit', panels.owner(3))
  for tier = 1, 3 do
    local count = wafer and area * (5 - tier) or panels.plates[tier][size]
    material.add(panels.name(tier, size), silicon, count, tier == 1 and 'bob-silicon-processing' or nil, panels.owner(tier))
  end
end
