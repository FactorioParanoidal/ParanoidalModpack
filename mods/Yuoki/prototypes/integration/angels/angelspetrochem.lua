if not mods.angelspetrochem or not settings.startup["yuoki-uc-from-fluids"].value then return end

-- Use the recipe's actual input after fluid conversion, not the name of
-- an assumed global override or of a same-named item.
for _, name in ipairs({"y-lightoil2uc", "y-heavyoil2uc", "y-petroleum", "y-lubricant2uc"}) do
	local recipe = data.raw.recipe[name]
	for _, input in ipairs(recipe and recipe.ingredients or {}) do
		if input.type == "fluid" then
			yi.lib.recipe.atomics.update_d_icon("fluid", input.name, "recipe", name, "down")
			break
		end
	end
end
