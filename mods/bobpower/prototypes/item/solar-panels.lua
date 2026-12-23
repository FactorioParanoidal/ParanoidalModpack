if not settings.startup['bobmods-power-solar'].value then return end
local panels = require('prototypes.solar-series')
local electric = require('prototypes.item.electric')
local subgroup = 'bob-energy-solar-panel'
local weights, items = {10000, 20000, 40000}, {}
for tier = 1, 3 do
  for size, letter in ipairs({'a', 'b', 'c'}) do
    local name = panels.name(tier, size)
    local order = 'd[solar-panel]-a[solar-panel-' .. tier .. '-' .. letter .. ']'
    if name == 'solar-panel' then
      local base = data.raw.item[name]
      base.order, base.subgroup, base.weight = order, subgroup, weights[size]
    else
      items[#items + 1] = electric(name, 'solar-panel', subgroup, order, weights[size])
    end
  end
end
data:extend(items)
