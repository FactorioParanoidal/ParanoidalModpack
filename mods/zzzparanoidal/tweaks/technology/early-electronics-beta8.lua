-- Beta 8 normal: ранняя электроника, стартовые исследования и зелёная наука.
-- После OV.execute и energy-balance. Категории рецептов/характеристики машин не меняются.
local prerequisites = {
	["burner-mechanics"] = {}, -- роль прежней basic-automation
	["basic-logistics"] = {},
	["electricity"] = { "burner-mechanics" },
	["electronics"] = { "angels-coal-processing", "angels-solder-smelting-1" },
	["logistics-0"] = {},
	["logistics"] = { "basic-logistics", "logistics-0", "electricity", "electronics" },
	["logistic-science-pack"] = { "electronics", "angels-bronze-smelting-1", "logistics" },
	["electric-lab"] = { "lamp", "electronics" },
	["bob-electronics-machine-1"] = { "automation", "steel-processing" },
	["automation-2"] = { "automation", "steel-processing", "logistic-science-pack" },
	["bob-repair-pack-2"] = { "steel-processing", "electronics" },
	["angels-basic-chemistry"] = { "automation", "basic-fluid-handling" },
	["angels-ore-crushing"] = { "electricity" },
	["angels-metallurgy-1"] = { "angels-ore-crushing" },
	-- Зависимые узлы сверены с Beta 8, а не глобально переименованы с bob-electronics.
	["fast-inserter"] = { "logistics-2" },
	["electronics-machine-4"] = { "bob-electronics-machine-3", "space-science-pack" },
	["electronics-machine-5"] = { "electronics-machine-4", "observation-satellite" },
	["nanobots"] = { "logistics" },
}
local units = {
	["burner-mechanics"] = { count = 1, time = 15 }, -- Ускоренный старт по решению пользователя. Промежуточная цена: итоговое время задаёт research-beta8.lua.
	["basic-logistics"] = { count = 10, time = 30 },
	["logistics-0"] = { count = 10, time = 10 },
	["logistics"] = { count = 10, time = 15 },
	["bob-electronics-machine-1"] = { count = 30, time = 15 },
	["bob-repair-pack-2"] = { count = 20, time = 30 },
	["nanobots"] = { count = 30, time = 30 },
}
local research = require("tweaks.technology.finite-research")
for _, price in pairs(units) do price.ingredients = {{"automation-science-pack", 1}} end
local installed = research.batch(prerequisites, units)
local basic = installed["basic-logistics"]
if basic then basic.enabled = true; basic.hidden = false end

-- Открытия электроники разделились между двумя узлами 2.0. Возвращаем их старое место.
-- false означает стартовый рецепт без unlock; enabled задаёт recipe-патч.
-- AAI may not have supplied its alternative, or Bob Greenhouse hid it.
-- Do not strand the remaining circuit on bob-electronics when retiring it.
local wood = data.raw.recipe["electronic-circuit-wood"]
local circuit = wood and not wood.hidden and wood.name or "electronic-circuit"
local moves = {
	{ "bob-wooden-board", "electricity" },
	{ "bob-basic-circuit-board", "electricity" },
	{ "bob-basic-electronic-components", "electronics" },
	{ circuit, "electronics" },
	{ "angels-wire-tin", "electronics" },
	{ "condensator", "electricity" },
	{ "bi-wooden-pole-big", "electricity" },
	{ "transport-belt", "basic-logistics" },
	{ "burner-lab", false },
	{ "motor", false },
	{ "electric-motor", false },
	{ "copper-cable", false },
	{ "repair-pack", "electricity" },
	{ "bob-stone-mixing-furnace", "burner-mechanics" },
}
local unlocks = require("tweaks.technology.unlock-batch")
local transfers, skipped = {}, {}
for _, move in ipairs(moves) do
	local recipe, owner = data.raw.recipe[move[1]], move[2]
	if recipe and not recipe.hidden and (not owner or unlocks.active(installed[owner])) then
		transfers[#transfers + 1] = {move[1], owner and {owner} or {}}
	elseif recipe and not recipe.hidden and recipe.enabled == false then
		skipped[move[1]] = true
	end
end
unlocks.apply(transfers, false)

-- AAI normally locks the lab before Bob's optional burner phase adds its
-- own grant. Keep either load order usable without retiring a sole donor.
if unlocks.active(installed["electric-lab"]) then
	unlocks.move("lab", "bob-lab", "electric-lab")
end
local replacements = {
	["bob-electronics"] = {"electronics", "electricity", "logistic-science-pack", "fast-inserter"},
	["bob-lab"] = {"electric-lab", "logistic-science-pack"},
	["repair-pack"] = {"electricity", "bob-repair-pack-2"},
}
for name, targets in pairs(replacements) do
	local technology = data.raw.technology[name]
	local ready = technology and technology.max_level ~= "infinite"
	for _, target in ipairs(targets) do
		if data.raw.technology[target] and not unlocks.active(installed[target]) then ready = false end
	end
	if ready and next(skipped) then
		for _, effect in ipairs(technology.effects or {}) do
			if effect.type == "unlock-recipe" and skipped[effect.recipe] then ready = false break end
		end
	end
	-- A missing principal recipient is not an optional dependent.
	if ready and unlocks.active(installed[targets[1]]) then
		technology.enabled = false
		technology.hidden = true
	end
end
-- automation-science-pack пока оставлена: внешние зависимости ещё не сопоставлены.
