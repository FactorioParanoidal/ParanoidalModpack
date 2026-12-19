if not mods["omnimatter_energy"] then return end
local apply = require("__prismatic-belts__.prototypes.reskins")
local speed = require("__prismatic-belts__.prototypes.defines").belt_sprites
apply("basic-transport-belt", 0, "logistics-0", speed.turbo, { argb = "D17D7D7D", skip_loader = true })

-- Omnienergy's single-item recipes do not specify a main product.
for _, name in ipairs({ "basic-transport-belt", "transport-belt" }) do
	local item, recipe = data.raw.item[name], data.raw.recipe[name]
	if item and recipe and (item.icon or item.icons) then
		recipe.icon, recipe.icon_size, recipe.icons = item.icon, item.icon_size, item.icons
	end
end
