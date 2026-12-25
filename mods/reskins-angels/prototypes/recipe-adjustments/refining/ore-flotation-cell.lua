-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Current Angels supplies its own tints in angels-ore-refining-t2.
-- Only older providers of the unprefixed category need this fallback.
if not data.raw["recipe-category"]["ore-refining-t2"] then return end
for _, recipe_data in pairs(data.raw.recipe) do
	if recipe_data.categories and recipe_data.categories[1] == "ore-refining-t2" and not recipe_data.crafting_machine_tint then
		local primary, secondary = util.color("0"), util.color("0")

		-- Extract the ingredient fluid color
		for _, ingredient in pairs(recipe_data.ingredients or {}) do
			if ingredient.type == "fluid" then
				local fluid = data.raw.fluid[ingredient.name]
				primary = fluid and fluid.base_color

				goto next
			end
		end

		::next::

		-- Extract the result fluid color
		for _, result in pairs(recipe_data.results or {}) do
			if result.type == "fluid" then
				local fluid = data.raw.fluid[result.name]
				secondary = fluid and fluid.base_color

				goto finish
			end
		end

		::finish::

		-- Assign colors
		recipe_data.crafting_machine_tint = { primary = primary, secondary = secondary }
	end
end
