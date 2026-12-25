-- Constructors for the two Yuoki recipe catalogues. Do not share mutable rows:
-- the build adjusts the two sides of an exchange independently.
local M = {}
function M.item(name, amount)
	return {type = "item", name = name, amount = amount or 1}
end

function M.fluid(name, amount)
	return {type = "fluid", name = name, amount = amount or 1}
end

function M.group(group)
	return function(name, category, seconds, subgroup, order, ingredients, results, fields)
		local recipe = fields or {}
		recipe.type, recipe.name, recipe.enabled = "recipe", name, true
		recipe.group, recipe.subgroup, recipe.order = group, subgroup, order
		recipe.categories, recipe.energy_required = {category}, seconds
		recipe.ingredients, recipe.results = ingredients, results
		local first = results[1]
		recipe.main_product = recipe.main_product or first.name
		if recipe.icon then
			recipe.icon_size = recipe.icon_size or 64
		elseif not recipe.icons then
			-- Only for Yuoki products registered before the recipe catalogue.
			local source = data.raw[first.type][first.name]
			recipe.icon, recipe.icon_size = source.icon, source.icon_size
		end
		return recipe
	end
end

return M
