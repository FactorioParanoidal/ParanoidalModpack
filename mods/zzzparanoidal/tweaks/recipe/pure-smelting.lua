-- Both pure-ore passes run after OV. Restore just the existing recipe,
-- including its real primary product, before exposing it at ore crushing.
local bill = require("tweaks.recipe.fixed-bill")
local owner = "angels-ore-crushing"
return function(name, ore, plate, subgroup, order)
	if not data.raw.technology[owner] or not data.raw["item-subgroup"][subgroup] then return end
	local recipe = bill.apply(name, {
		time = 10.5,
		ingredients = {{type = "item", name = ore, amount = 8}},
		results = {
			{type = "item", name = plate, amount = 7},
			{type = "item", name = "angels-slag", amount = 1},
		},
		main_product = plate,
	})
	if not recipe then return end
	recipe.enabled, recipe.hidden = false, false
	recipe.subgroup, recipe.order = subgroup, order
	recipe.localised_name = {"item-name." .. plate}
	bobmods.lib.tech.add_recipe_unlock(owner, name)
end
