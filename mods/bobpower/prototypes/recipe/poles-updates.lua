if not settings.startup['bobmods-power-poles'].value then return end
local replace = require('prototypes.recipe.materials').replace
local item = data.raw.item
local function tier(level, structure, metal_tech, wire, fallback, wire_tech, fallback_tech)
  if not item[wire] then wire, wire_tech = fallback, fallback_tech end
  for _, kind in ipairs({'medium-electric-pole', 'big-electric-pole', 'substation'}) do
    local name = 'bob-' .. kind .. '-' .. level
    local owner = (kind == 'substation' and 'bob-electric-substation-' or 'bob-electric-pole-') .. level
    if level == 4 and kind == 'substation' then
      replace(name, 'processing-unit', 'bob-advanced-processing-unit', 'bob-advanced-processing-unit', owner)
    end
    replace(name, 'steel-plate', structure, metal_tech, owner)
    replace(name, 'copper-plate', wire, wire_tech, owner)
  end
end

tier(2, 'bob-aluminium-plate', 'bob-aluminium-processing', 'bob-tinned-copper-cable', 'bob-tin-plate')
tier(3, 'bob-titanium-plate', 'bob-titanium-processing', 'bob-insulated-cable', 'bob-silver-plate')
tier(4, 'bob-nitinol-alloy', 'bob-nitinol-processing', 'bob-gilded-copper-cable', 'bob-gold-plate',
  'bob-advanced-processing-unit', 'bob-gold-processing')
