-- Mark the first powder route without replacing a skin or modifying the item.
local recipe = data.raw.recipe["angels-powder-tungsten"]
if recipe then
  if not recipe.icon and not (recipe.icons and recipe.icons[1]) then
    local item = data.raw.item[recipe.name]
    if item then recipe.icon, recipe.icon_size, recipe.icons = item.icon, item.icon_size, item.icons end
  end
  extangels.number_existing(recipe, 1, angelsmods.smelting.number_tint)
end
