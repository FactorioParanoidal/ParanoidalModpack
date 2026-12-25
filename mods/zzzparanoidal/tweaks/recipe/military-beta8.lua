-- Beta 8 normal: рецепты открытий military I–III, без изменения оружия и категорий.
local ingredients = {
	["shotgun-shell"] = {
		{ type = "item", name = "copper-plate", amount = 10 },
		{ type = "item", name = "iron-plate", amount = 10 },
	},
	["piercing-rounds-magazine"] = {
		{ type = "item", name = "copper-plate", amount = 25 },
		{ type = "item", name = "steel-plate", amount = 1 },
	},
	["bob-rifle"] = {
		{ type = "item", name = "steel-plate", amount = 10 },
		{ type = "item", name = "bob-steel-gear-wheel", amount = 10 },
		{ type = "item", name = "bob-aluminium-plate", amount = 5 },
	},
	["bob-sniper-rifle"] = {
		{ type = "item", name = "steel-plate", amount = 10 },
		{ type = "item", name = "wood", amount = 10 },
		{ type = "item", name = "bob-glass", amount = 2 },
		{ type = "item", name = "bob-steel-gear-wheel", amount = 10 },
	},
}
local bill = require("tweaks.recipe.fixed-bill")
for name, list in pairs(ingredients) do
	local spec = { ingredients = list }
	if name == "piercing-rounds-magazine" then
		spec.time = 3
		spec.results = { { type = "item", name = name, amount = 1 } }
	end
	bill.apply(name, spec)
end
if data.raw.recipe["light-armor"] and data.raw.technology["military"] then
	data.raw.recipe["light-armor"].enabled = false
end
