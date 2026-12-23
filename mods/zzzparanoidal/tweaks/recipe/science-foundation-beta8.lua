-- Beta 8 normal: красная наука доступна изначально, химическая выдаёт одну колбу.
-- Ручной крафт 15 научных пакетов восстановлен по отдельному согласованию.
-- Ингредиенты, время, продуктивность и характеристики станков 2.0 не меняем.
local industries_tech = mods["angelsindustries"] and angelsmods.industries.tech
if not industries_tech then
	local automation = data.raw.recipe["automation-science-pack"]
	if automation then automation.enabled = true end

	local chemical = data.raw.recipe["chemical-science-pack"]
	local results = bobmods.lib.recipe.prepare_fixed_yield(chemical, "chemical-science-pack", 1)
	if results then chemical.results = results end
end

-- После позднего запрета ручного крафта науки в AAI data-final-fixes.
-- Только согласованные рецепты: телескопы и sci-компоненты не затрагиваем.
local function allow_handcraft(names)
	for _, name in ipairs(names) do
		local recipe = data.raw.recipe[name]
		if recipe then bobmods.lib.recipe.set_main_category(recipe, "crafting") end
	end
end
if not industries_tech then
	allow_handcraft({
		"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
		"military-science-pack", "production-science-pack", "utility-science-pack",
	})
end
allow_handcraft({
	"bob-advanced-logistic-science-pack", "bob-science-pack-gold", "bob-alien-science-pack",
	"bob-alien-science-pack-blue", "bob-alien-science-pack-orange", "bob-alien-science-pack-purple",
	"bob-alien-science-pack-yellow", "bob-alien-science-pack-green", "bob-alien-science-pack-red",
})
