if not settings.startup['bobmods-power-accumulators'].value then return end
local series = require('prototypes.accumulator-series')
local electric = require('prototypes.item.electric')
local subgroup = 'bob-energy-accumulator'
local items = {}
for tier, letter in ipairs({'a', 'b', 'c'}) do
  for _, row in ipairs(series) do
    local name = series.name(row, tier)
    local order = 'e[accumulator]-a[accumulator]-' .. letter .. '-' .. row.order
    if name == 'accumulator' then
      local base = data.raw.item[name]
      base.order, base.subgroup, base.weight = order, subgroup, row.weight
    else
      items[#items + 1] = electric(name, 'accumulator', subgroup, order, row.weight)
    end
  end
end
data:extend(items)
