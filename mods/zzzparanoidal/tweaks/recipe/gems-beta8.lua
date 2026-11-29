-- Beta 8 normal: кристаллизация шести руд и карбид кремния для шлифовального круга.
-- Категории и продуктивность не меняются.
if not mods["bobplates"] or not mods["angelsrefining"] then return end
for index = 1, 6 do
	local recipe = data.raw.recipe["angels-ore7-crystallization-" .. index]
	if recipe and data.raw.item["angels-catalysator-green"] then
		-- Сапфир и рубин без катализатора сохраняют базовый расход затравки: 50 + 25 / 2.
		local early = index == 1 or index == 3
		recipe.ingredients = { { type = "fluid", name = "angels-crystal-seedling", amount = early and 62.5 or 50 } }
		if not early then
			recipe.ingredients[2] = { type = "item", name = "angels-catalysator-green", amount = 1 }
		end
	end
end
local carbide = data.raw.recipe["bob-silicon-carbide"]
if carbide then
	carbide.ingredients = {
		{ type = "item", name = "bob-silicon-powder", amount = 1 },
		{ type = "item", name = "angels-solid-carbon", amount = 1 },
	}
	carbide.results = { { type = "item", name = "bob-silicon-carbide", amount = 2 } }
end
