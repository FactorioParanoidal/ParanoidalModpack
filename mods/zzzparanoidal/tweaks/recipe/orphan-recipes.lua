-- Рецепты, которые существуют в сборке, но ничем не открываются (аудит 2026-10-20).
-- Проверяем действующие технологии на момент этой правки после OV.execute().
local active = require("tweaks.technology.unlock-batch").active

-- Без открывающей технологии рецепт только засоряет меню и Factoriopedia: скрываем.
-- *-dropship-unboxing — ERPCTbaAB2 заменяет их на random-dropship-unboxing;
-- angels-gas-nitrogen-monoxide-2 — в Beta 8 намеренно не открывался (oberhaul-petrochem-port.lua).
local hide_candidates = {
	"copper-dropship-unboxing",
	"iron-dropship-unboxing",
	"angels-gas-nitrogen-monoxide-2",
}
local missing, count = {}, 0
local brick, tech = "hazard-concrete-brick", "angels-stone-smelting-2"
if data.raw.recipe[brick] and active(data.raw.technology[tech]) then missing[brick], count = true, 1 end
for _, name in ipairs(hide_candidates) do
	local recipe = data.raw.recipe[name]
	if recipe and recipe.enabled == false and not recipe.hidden then
		missing[name], count = true, count + 1
	end
end
if count == 0 then return end
for _, technology in pairs(data.raw.technology) do
	if technology.effects and technology.enabled ~= false and not technology.hidden then
		for _, effect in pairs(technology.effects) do
			if effect.type == "unlock-recipe" and missing[effect.recipe] then
				missing[effect.recipe], count = nil, count - 1
				if count == 0 then return end
			end
		end
	end
end
-- Бетонный кирпич с полосами открывается вместе с бетонным кирпичом Angels.
if missing[brick] then bobmods.lib.tech.add_recipe_unlock(tech, brick) end
for _, name in ipairs(hide_candidates) do
	if missing[name] then data.raw.recipe[name].hidden = true end
end
