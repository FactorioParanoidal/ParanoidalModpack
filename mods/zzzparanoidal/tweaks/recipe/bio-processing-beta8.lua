-- Beta 8 normal: стартовые дротики, кислород для биомассы и выход серы.
-- Категории, продуктивность и все характеристики машин/боеприпасов остаются 2.0.
if not mods["Bio_Industries_2"] then return end
local bill = require("tweaks.recipe.fixed-bill")
local owner = data.raw.technology["bi-dart-turret"]
if owner and owner.enabled ~= false and not owner.hidden then
	for _, name in ipairs({ "bi-dart-turret", "bi-dart-rifle", "bi-dart-magazine-basic" }) do
		local recipe = data.raw.recipe[name]
		if recipe and bobmods.lib.tech.has_recipe_unlock(owner.name, name) then recipe.enabled = false end
	end
end
for tier = 2, 3 do
	local inputs = {
		{ type = "fluid", name = "water", amount = 90 },
		{ type = "fluid", name = "angels-gas-oxygen", amount = 10 },
		{ type = "fluid", name = "bi-biomass", amount = 10 },
	}
	if tier == 3 then inputs[4] = { type = "item", name = "bi-ash", amount = 10 } end
	bill.apply("bi-biomass-" .. tier, {ingredients = inputs})
end
bill.apply("bi-sulfur-angels", {time = 12, results = {{ type = "item", name = "sulfur", amount = 8 }}})
