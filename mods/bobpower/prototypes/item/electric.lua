-- Keep each inventory sound independent: later sound and skin mods can
-- adjust a particular item or action without affecting the whole power grid.
local function sound(id)
  return {filename = '__base__/sound/item/electric-large-inventory-' .. id .. '.ogg', volume = 0.7}
end
return function(name, base, subgroup, order, weight)
  return {
    type = 'item', name = name, place_result = name, icon = '__base__/graphics/icons/' .. base .. '.png',
    icon_size = 64, subgroup = subgroup, order = order, weight = weight, stack_size = 50,
    drop_sound = sound('move'), inventory_move_sound = sound('move'), pick_sound = sound('pickup'),
  }
end
