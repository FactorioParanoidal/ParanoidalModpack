-- Первые потребители обработанных поздних камней в независимых ветках.
local technologies, recipes = data.raw.technology, data.raw.recipe
local gate = technologies["paranoidal-late-gem-processing"]
if not gate or gate.hidden or gate.enabled == false then return end

-- Only the late stones are gates. A wheel, powder by-product or unrelated
-- unlock added by another mod must not push an early branch behind this one.
local stones, late_gems = {}, {}
for _, stone in ipairs(require("tweaks.gem-tiers")) do
	if not stone.early then
		for tier = 3, 5 do stones["bob-" .. stone.name .. "-" .. tier] = true end
	end
end
for _, effect in ipairs(gate.effects or {}) do
	local recipe = effect.type == "unlock-recipe" and recipes[effect.recipe]
	if recipe and not recipe.hidden then
		for _, product in ipairs(recipe.results or {}) do
			local name = product.name or product[1]
			if stones[name] and (product.type or "item") == "item" and (product.probability or 1) > 0
				and (product.amount or product.amount_max or product[2] or 0) > 0 then late_gems[name] = true end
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

if not next(late_gems) then return end
local ancestors, stack = {[gate.name] = true}, {gate}
while #stack > 0 do
	local technology = table.remove(stack)
	for _, name in ipairs(technology.prerequisites or {}) do
		if not ancestors[name] and technologies[name] then
			ancestors[name], stack[#stack + 1] = true, technologies[name]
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
	if technology and not ancestors[name] and technology.enabled ~= false and not technology.hidden then
		for _, effect in ipairs(technology.effects or {}) do
			local recipe = effect.type == "unlock-recipe" and recipes[effect.recipe]
			if recipe and not recipe.hidden and needs_gem(recipe) then
				bobmods.lib.tech.add_prerequisite(name, gate.name)
				break
			end
		end
	end
end
