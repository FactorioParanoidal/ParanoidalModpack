-- После OV и чужих правок рецептов: цены Beta 8 и единственное открытие каждого тира.
local tiers = require("prototypes.seafloor-pumps.tiers")

local unlocks = require("tweaks.technology.unlock-batch")
local opener = {}
for _, spec in ipairs(tiers) do
	local recipe = data.raw.recipe[spec.name]
	if recipe then
		recipe.ingredients = table.deepcopy(spec.ingredients)
		recipe.energy_required = spec.energy_required
		if unlocks.active(data.raw.technology[spec.technology]) then opener[spec.name] = spec.technology end
	end
end

if not next(opener) then return end
unlocks.remove_where(function(recipe, _, name)
	return opener[recipe] and opener[recipe] ~= name
end)
for recipe, name in pairs(opener) do bobmods.lib.tech.add_recipe_unlock(name, recipe) end
