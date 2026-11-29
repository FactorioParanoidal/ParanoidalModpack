-- Первые потребители обработанных поздних камней в независимых ветках.
local technologies, recipes = data.raw.technology, data.raw.recipe
local gate = technologies["paranoidal-late-gem-processing"]
if not gate then return end

local late_gems = {}
for _, effect in ipairs(gate.effects or {}) do
	if effect.type == "unlock-recipe" then
		for _, product in ipairs(recipes[effect.recipe].results or {}) do
			late_gems[product.name or product[1]] = true
		end
	end
end

local function needs_gem(recipe)
	for _, ingredient in ipairs(recipe.ingredients or {}) do
		if (ingredient.type or "item") == "item" and late_gems[ingredient.name or ingredient[1]] then
			return true
		end
	end
end

local branches = {
	"angels-bio-processing-alien-3",
	"bob-efficiency-module-5",
	"bob-laser-rifle-ammo-3",
	"bob-laser-turrets-3",
	"bob-night-vision-equipment-3",
	"bob-personal-laser-defense-equipment-3",
	"bob-pollution-clean-module-6",
	"bob-pollution-create-module-6",
	"bob-productivity-module-5",
	"bob-speed-module-5",
	"bob-vehicle-laser-defense-equipment-3",
	"destroyer",
	"quality-module-3",
}
for _, name in ipairs(branches) do
	local technology = technologies[name]
	if technology and technology.enabled ~= false and not technology.hidden then
		for _, effect in ipairs(technology.effects or {}) do
			local recipe = effect.type == "unlock-recipe" and recipes[effect.recipe]
			if recipe and not recipe.hidden and needs_gem(recipe) then
				bobmods.lib.tech.add_prerequisite(name, gate.name)
				break
			end
		end
	end
end
