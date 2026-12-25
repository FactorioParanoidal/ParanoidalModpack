if not settings.startup['bobmods-power-poles'].value then return end
local poles = require('prototypes.pole-series')
local electric = require('prototypes.item.electric')
local items = {}
data.raw.item['small-electric-pole'].weight = 20000
for _, row in ipairs(poles) do
  local prefix = 'a[energy]-' .. row.order .. '[' .. row.base .. '-'
  local base = data.raw.item[row.base]
  base.order, base.weight = prefix .. '1]', row.weight
  for tier = 2, #row.levels + 1 do
    items[#items + 1] = electric(poles.name(row, tier), row.base, 'energy-pipe-distribution',
      prefix .. tier .. ']', row.weight)
  end
end
data:extend(items)
