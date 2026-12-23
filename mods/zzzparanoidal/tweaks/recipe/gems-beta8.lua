-- Beta 8 normal: кристаллизация шести руд и карбид кремния для шлифовального круга.
-- Категории и продуктивность не меняются.
if not mods["bobplates"] or not mods["angelsrefining"] then return end
local bill = require("tweaks.recipe.fixed-bill")
for _, stone in ipairs(require("tweaks.gem-tiers")) do
	-- Сапфир и рубин не зависят от наличия зелёного катализатора: 50 + 25 / 2.
	local early = stone.early
	local inputs = {{type = "fluid", name = "angels-crystal-seedling", amount = early and 62.5 or 50}}
	if not early then inputs[2] = {type = "item", name = "angels-catalysator-green", amount = 1} end
	bill.apply(stone.recipe, {ingredients = inputs})
end
bill.apply("bob-silicon-carbide", {
	ingredients = {
		{type = "item", name = "bob-silicon-powder", amount = 1},
		{type = "item", name = "angels-solid-carbon", amount = 1},
	},
	results = {{type = "item", name = "bob-silicon-carbide", amount = 2}},
})
