-- Beta 8 normal: оставшиеся цены компонентов ракет Bob (атомный артснаряд Bob удалён: removals/nuclear-duplicates).
if not mods["bobwarfare"] then return end
local ingredients = {
	["bob-rocket-engine"] = {
		{ type = "item", name = "tungsten-plate", amount = 1 },
		{ type = "item", name = "bob-tungsten-gear-wheel", amount = 1 },
	},
	["bob-rocket-body"] = {
		{ type = "item", name = "bob-rocket-engine", amount = 1 },
		{ type = "item", name = "processing-unit", amount = 1 },
		{ type = "fluid", name = "bob-liquid-fuel", amount = 10 },
		{ type = "item", name = "bob-aluminium-plate", amount = 1 },
	},
}
require("tweaks.recipe.fixed-bill").inputs(ingredients)
