-- Each producer owns a separate pair of sounds shared by its powders.
return function()
  local move = {filename = "__base__/sound/item/sulfur-inventory-move.ogg", volume = 0.7, speed = 1.3}
  local pick = {filename = "__base__/sound/item/landfill-inventory-pickup.ogg", volume = 0.6, speed = 1.2}
  return function(id, size, stack, weight, order)
    return {
      type = "item", name = "bob-" .. id, icon = "__bobrevamp__/graphics/icons/" .. id .. ".png", icon_size = size,
      subgroup = "bob-resource-chemical", order = "f[" .. (order or id) .. "]", stack_size = stack, weight = weight,
      drop_sound = move, inventory_move_sound = move, pick_sound = pick,
    }
  end
end
