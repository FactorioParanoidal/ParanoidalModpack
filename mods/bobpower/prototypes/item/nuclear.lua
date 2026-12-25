if not settings.startup['bobmods-power-nuclear'].value then return end
local tiers = require('prototypes.nuclear-series')
local function sound(id, volume)
  return {filename = '__base__/sound/item/reactor-inventory-' .. id .. '.ogg', volume = volume}
end
local additions = {}
for tier, spec in ipairs(tiers) do
  local item = data.raw.item[tiers[1].name]
  if tier > 1 then
    item = {
      type = 'item', name = spec.name, icon = '__base__/graphics/icons/nuclear-reactor.png', icon_size = 64,
      subgroup = 'energy', place_result = spec.name, stack_size = 10,
      drop_sound = sound('move', 0.7), inventory_move_sound = sound('move', 0.7), pick_sound = sound('pickup', 0.6),
    }
    additions[#additions + 1] = item
  end
  item.order = 'f[nuclear-energy]-a[reactor-' .. tier .. ']'
  item.weight = 1000000
end
data:extend(additions)
