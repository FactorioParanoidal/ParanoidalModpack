-- from KaoExtended
require("__zzzparanoidal__.paralib")
paralib.bobmods.lib.tech.add_recipe_unlock("steel-processing", "basic-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-invar-smelting-1", "intermediate-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("bob-titanium-processing", "advanced-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("bob-tungsten-processing", "anotherworld-structure-components")

paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-smelting-1", "angels-iron-gear-wheel-stack-casting")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-smelting-2", "angels-iron-gear-wheel-stack-casting-fast")

paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-smelting-1", "angels-iron-gear-wheel-stack-converting")

paralib.bobmods.lib.tech.add_recipe_unlock("angels-sulfur-processing-1", "condensator2")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-aluminium-smelting-1", "condensator3")

paralib.bobmods.lib.tech.add_recipe_unlock("logistic-science-pack", "simple-io")
paralib.bobmods.lib.tech.add_recipe_unlock("advanced-circuit", "standart-io")
paralib.bobmods.lib.tech.add_recipe_unlock("processing-unit", "advanced-io")
paralib.bobmods.lib.tech.add_recipe_unlock("bob-advanced-processing-unit", "predictive-io")
paralib.bobmods.lib.tech.add_recipe_unlock("bob-advanced-processing-unit", "intelligent-io")

paralib.bobmods.lib.tech.add_recipe_unlock("logistic-science-pack", "sci-component-2")
paralib.bobmods.lib.tech.add_recipe_unlock("chemical-science-pack", "sci-component-3")

paralib.bobmods.lib.tech.add_recipe_unlock("production-science-pack", "sci-component-5")
paralib.bobmods.lib.tech.add_recipe_unlock("utility-science-pack", "sci-component-4")

paralib.bobmods.lib.tech.add_recipe_unlock("military-science-pack", "sci-component-m")
paralib.bobmods.lib.tech.add_recipe_unlock("bob-advanced-logistic-science-pack", "sci-component-l")
paralib.bobmods.lib.tech.add_recipe_unlock("advanced-circuit", "sci-component-o")

paralib.bobmods.lib.tech.add_recipe_unlock("advanced-circuit", "advsci-component-3")
paralib.bobmods.lib.tech.add_recipe_unlock("processing-unit", "advsci-component-4")
-- end from KaoExtended
-- добавляем зависимости в техологии для последовательности развития
paralib.bobmods.lib.tech.add_prerequisite("bob-electronics-machine-1", "steel-processing")
paralib.bobmods.lib.tech.add_prerequisite("radar", "electronics")
paralib.bobmods.lib.tech.add_prerequisite("electric-lab", "electronics")
paralib.bobmods.lib.tech.add_prerequisite("logistic-science-pack", "electronics")
paralib.bobmods.lib.tech.add_prerequisite("logistic-science-pack", "angels-bronze-smelting-1")
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-wood-processing", "bi-tech-bio-farming")
paralib.bobmods.lib.tech.add_prerequisite("angels-metallurgy-1", "angels-ore-crushing")
paralib.bobmods.lib.tech.add_prerequisite("angels-lead-smelting-1", "angels-basic-chemistry-2")
--зеленые банки к зеленым банкам
paralib.bobmods.lib.tech.add_prerequisite("warehouse-research", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("OilBurning", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bob-steel-axe-2", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bob-area-drills-1", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("fluid-handling", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("remelting-alloy-mixer-1", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bob-chemical-processing-2", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("angels-ironworks-1", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("nanobots-cliff", "logistic-science-pack")
--синие банки
paralib.bobmods.lib.tech.add_prerequisite("remelting-alloy-mixer-2", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-speed-1", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bet-tech", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("roboport-interface", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("toolbelt-2", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-storage-1", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bob-steel-axe-4", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("research-speed-3", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("inserter-capacity-bonus-3", "chemical-science-pack")
-- paralib.bobmods.lib.tech.add_prerequisite("OilBurning-3", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("advanced-aerodynamics", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("mining-productivity-2", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filter-cleaning-3", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-3", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("inserter-stack-size-bonus-2", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("physical-projectile-damage-5", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("refined-flammables-3", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("weapon-shooting-speed-5", "chemical-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("laser-shooting-speed-3", "chemical-science-pack")

--paralib.bobmods.lib.tech.add_prerequisite ("xxx", "chemical-science-pack")

--фиолетовые

--paralib.bobmods.lib.tech.add_prerequisite ("xxx", "production-science-pack")

--убираем некоторые зависимости
paralib.bobmods.lib.tech.remove_prerequisite("angels-lead-smelting-1", "angels-basic-chemistry")
--перенос электролиза дальше по дереву
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-basic-chemistry", "angels-electrolyser")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-basic-chemistry", "angels-dirt-water-separation")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-basic-chemistry", "angels-catalyst-metal-carrier")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-basic-chemistry", "angels-catalyst-metal-red")

paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "angels-electrolyser")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "angels-dirt-water-separation")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "angels-catalyst-metal-carrier")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "angels-catalyst-metal-red")
--###############################################################################################
--целюлозное волокно в переработку древесины
paralib.bobmods.lib.tech.add_recipe_unlock("angels-bio-wood-processing", "angels-cellulose-fiber-raw-wood")
-------------------------------------------------------------------------------------------------
--паровой манипулятор в автоматику
paralib.bobmods.lib.recipe.enabled("bob-steam-inserter", false)
-------------------------------------------------------------------------------------------------
--стекло из кварца в сортировку
paralib.bobmods.lib.tech.add_recipe_unlock("angels-ore-crushing", "bob-glass")
-------------------------------------------------------------------------------------------------
--стекло из дробленки сортировку
paralib.bobmods.lib.tech.add_recipe_unlock("angels-ore-crushing", "glass-from-ore4")

--убираем неправильные зависимости
paralib.bobmods.lib.tech.remove_prerequisite("angels-stone-smelting-2", "concrete") --бетон
paralib.bobmods.lib.tech.remove_prerequisite("angels-plastic-1", "plastics") --пластик
--cement processing 2 без синих банок (как в 1.1)
paralib.bobmods.lib.tech.remove_prerequisite("angels-stone-smelting-2", "chemical-science-pack")
paralib.bobmods.lib.tech.set_science_packs("angels-stone-smelting-2", {
	{ "automation-science-pack", 1 },
	{ "logistic-science-pack", 1 },
})

-- добавляем зависимости в техологии для последовательности развития
paralib.bobmods.lib.tech.add_prerequisite("concrete", "angels-stone-smelting-2") --бетон
paralib.bobmods.lib.tech.add_prerequisite("angels-steel-smelting-1", "angels-nitrogen-processing-1") --сталь
paralib.bobmods.lib.tech.add_prerequisite("angels-steel-smelting-1", "angels-flare-stack") --сталь
paralib.bobmods.lib.tech.add_prerequisite("angels-invar-smelting-1", "bob-brass-processing") --латунь перед инваром, как в прогрессии 1.1
paralib.bobmods.lib.tech.add_prerequisite("plastics", "angels-plastic-1") --пластик

--Фикс магния
paralib.bobmods.lib.tech.add_prerequisite("advanced-magnesium-smelting", "angels-ore-processing-4") --добавить пресс гранулятор мк4
paralib.bobmods.lib.tech.add_prerequisite("advanced-magnesium-smelting", "angels-metallurgy-4") --добавить доменки мк4


--Фикс техи турбины
paralib.bobmods.lib.tech.remove_recipe_unlock("nuclear-power", "steam-turbine") --удаляем вторую турбину мк1 (AKMF)
paralib.bobmods.lib.tech.add_prerequisite("bob-steam-turbine-1", "nuclear-power") --добавить теху в ядерку

paralib.bobmods.lib.tech.add_prerequisite("bob-radar-2", "radar") --Добавим радар1 к радару2

--фикс недоступности исследования артиллерии
paralib.bobmods.lib.tech.remove_prerequisite("artillery", "radar")

--удалены зеленые катализаторы из дублирующего исследования (теперь он в шлаке где и должен быть)
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-geode-processing-2", "angels-catalysator-green")

--Перенос Каркаса 1 в Металлургию 1 (AKMF)
paralib.bobmods.lib.tech.remove_recipe_unlock("steel-processing", "basic-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-1", "basic-structure-components")

-- Каркас 2 и инвар — в Металлургию 2; электролиз цинка/никеля — раньше, к электролизёру I.
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-zinc-smelting-1", "bob-zinc-electrolysis-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-nickel-smelting-1", "bob-nickel-electrolysis-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-invar-smelting-1", "bob-invar-alloy-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "bob-zinc-electrolysis-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-basic-chemistry-2", "bob-nickel-electrolysis-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-2", "bob-invar-alloy-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-invar-smelting-1", "intermediate-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-2", "intermediate-structure-components")
-- Газовый резервуар требует Каркас 2 — открываем его вместе с каркасом, а не в Переработке газа.
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-gas-processing", "angels-storage-tank-1")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-2", "angels-storage-tank-1")

--Перенос Каркаса 3, примитивного Титана и Кобальта в Металлургию 3 (AKMF https://discord.com/channels/569536773701500928/1196117081691795496)
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-cobalt-smelting-1", "cobalat-electrolysis-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-cobalt-steel-smelting-1", "bob-cobalt-steel-alloy-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-titanium-smelting-1", "bob-titanium-electrolysis-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-3", "cobalat-electrolysis-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-3", "bob-cobalt-steel-alloy-x")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-3", "bob-titanium-electrolysis-x")
paralib.bobmods.lib.tech.remove_recipe_unlock("bob-titanium-processing", "advanced-structure-components")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-metallurgy-3", "advanced-structure-components")

--фикс технологий: Продвинутое исследование после турбо пакетников (AKMF)
paralib.bobmods.lib.tech.add_prerequisite("bob-advanced-research", "bob-bulk-inserter-3")

--Состав науки advanced/alien research: +production под вход bob-bulk-inserter-3 (он уже требует production)
paralib.bobmods.lib.tech.set_science_packs("bob-advanced-research", {
	{ "automation-science-pack", 1 },
	{ "logistic-science-pack", 1 },
	{ "chemical-science-pack", 1 },
	{ "production-science-pack", 1 },
})
if data.raw.technology["bob-alien-research"] then
	paralib.bobmods.lib.tech.set_science_packs("bob-alien-research", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "military-science-pack", 1 },
		{ "chemical-science-pack", 1 },
		{ "production-science-pack", 1 },
	})
end

-- --Добавлен дополнительный уровень технологий для Жидк.Бойлеров 4, 5 в соответсвии с их рецептом (AKMF)
if data.raw.technology["OilBurning-4"] then
	paralib.bobmods.lib.tech.set_science_packs("OilBurning-4", {
		{ "automation-science-pack", 2 },
		{ "logistic-science-pack", 2 },
		{ "chemical-science-pack", 2 },
		{ "production-science-pack", 2 },
	})
end
if data.raw.technology["OilBurning-5"] then
	paralib.bobmods.lib.tech.set_science_packs("OilBurning-5", {
		{ "automation-science-pack", 2 },
		{ "logistic-science-pack", 2 },
		{ "chemical-science-pack", 2 },
		{ "production-science-pack", 2 },
		{ "utility-science-pack", 2 },
	})
end
--Ремонт дерева исследований
paralib.bobmods.lib.tech.add_prerequisite("nuclear-power", "bob-boiler-4") --Ставим ядерку под Бойлер МК4
paralib.bobmods.lib.tech.add_prerequisite("gun-turret", "electricity") -- Beta 8: действующая технология AAI
paralib.bobmods.lib.tech.add_prerequisite("angels-basic-chemistry-2", "angels-metallurgy-1") --базовая химия 2
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-processing-green", "angels-metallurgy-1") --водоросли 2
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-processing-green", "electronics") --водоросли 2
paralib.bobmods.lib.tech.add_prerequisite("angels-steel-smelting-2", "angels-strand-casting-1") --сталь 2 под МНЛЗ
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-1", "automation-2") --фильтры под автомат 2
paralib.bobmods.lib.tech.add_prerequisite("angels-water-treatment-2", "angels-metallurgy-2") --гидростанцию 2 под металлургию 2
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-chemistry-1", "angels-metallurgy-2") --химию 2 под металлургию 2
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-2", "advanced-circuit") --фильтры 2 под контроллеры
paralib.bobmods.lib.tech.remove_prerequisite("angels-zinc-smelting-1", "angels-metallurgy-2") --металлургия 2 под латунь
paralib.bobmods.lib.tech.remove_prerequisite("bob-zinc-processing", "angels-sulfur-processing-1") --металлургия 2 под латунь
paralib.bobmods.lib.tech.remove_prerequisite("angels-brass-smelting-1", "angels-zinc-smelting-1") --металлургия 2 под латунь
paralib.bobmods.lib.tech.add_prerequisite("angels-zinc-smelting-1", "angels-metallurgy-2") --цинк под металлургию 2
paralib.bobmods.lib.tech.add_prerequisite("angels-water-washing-2", "angels-metallurgy-2") --промывка 2  под металлургию 2
paralib.bobmods.lib.tech.add_prerequisite("angels-ore-powderizer", "angels-stone-smelting-1") --измельчитель под кирпич
paralib.bobmods.lib.tech.add_prerequisite("offshore-mk2-pump", "advanced-circuit") --ставим их вниз
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-refugium-fish-2", "advanced-circuit") --аквариум 2 под электронику 2
paralib.bobmods.lib.tech.add_prerequisite("bob-drills-3", "angels-cobalt-steel-smelting-1") --буры3 под кобальт (нумерация Bob 2.0 +1, пачка 01)
paralib.bobmods.lib.tech.add_prerequisite("bob-area-drills-2", "angels-cobalt-steel-smelting-1") --буры3 под кобальт
paralib.bobmods.lib.tech.add_prerequisite("warehouse-logistics-research-1", "construction-robotics") --склады под роботов
paralib.bobmods.lib.tech.add_prerequisite("warehouse-logistics-research-1", "logistic-robotics") --склады под роботов
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-refugium-fish-3", "processing-unit") --аквариум 3 под электронику 3
paralib.bobmods.lib.tech.add_prerequisite("angels-bio-refugium-fish-3", "angels-titanium-smelting-1") --аквариум 3 под титан
paralib.bobmods.lib.tech.add_prerequisite("remelting-alloy-mixer-3", "production-science-pack") --смешиватель мк3 под производственн пакеты
paralib.bobmods.lib.tech.add_prerequisite("offshore-mk3-pump", "angels-titanium-smelting-1") --насос 3 под титан
paralib.bobmods.lib.tech.add_prerequisite("logistics-3", "angels-titanium-smelting-1") --логистика 3 под титан
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-4", "processing-unit") --фильтры 3 под электронику 3
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-4", "angels-titanium-smelting-1") --фильтры 3 под титан
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-4", "production-science-pack") --фильтры 3 под производственн пакеты
-- Aircraft выбирает источник сплава при замене материала. Не возвращать
-- отключённую ветку Angels поверх запасной технологии Bob после OV.
local cobalt_steel = data.raw.technology["angels-cobalt-steel-smelting-1"]
if cobalt_steel and not cobalt_steel.hidden and cobalt_steel.enabled ~= false then
	paralib.bobmods.lib.tech.add_prerequisite("gunships", cobalt_steel.name)
end
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filter-cleaning-4", "production-science-pack") --фильтры 4 под производственн пакеты
paralib.bobmods.lib.tech.add_prerequisite("afterburner", "utility-science-pack") --форсаж под утилити пакеты
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-bio-processing", "production-science-pack") --водоросли 5 под производственн пакеты
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-bio-processing", "utility-science-pack") --водоросли 5 под утилити пакеты
paralib.bobmods.lib.tech.add_prerequisite("angels-stone-smelting-4", "angels-titanium-smelting-1") --титановый кирпич под титан
paralib.bobmods.lib.tech.add_prerequisite("bob-steel-axe-5", "production-science-pack") --кирка 5 под производственн пакеты
paralib.bobmods.lib.tech.add_prerequisite("logistics-3", "angels-ironworks-3") --логистика 3 под титан
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-chemistry-5", "bob-advanced-processing-unit") --продв химия 5 под контроллеры
paralib.bobmods.lib.tech.add_prerequisite("offshore-mk4-pump", "bob-advanced-processing-unit") --насос 4  под контроллеры 3
paralib.bobmods.lib.tech.add_prerequisite("CW-air-filtering-4", "bob-advanced-processing-unit") --фильтры 4  под контроллеры 3
paralib.bobmods.lib.tech.add_prerequisite("bob-electric-energy-accumulators-3", "bob-advanced-processing-unit") --аккумуляторы 3  под контроллеры 3
paralib.bobmods.lib.tech.add_prerequisite("railway", "concrete") --рельсы под БЕТОН наконец-то
paralib.bobmods.lib.tech.add_prerequisite("bi-tech-organic-plastic", "production-science-pack") --биопластик под производственн пакеты
paralib.bobmods.lib.tech.add_prerequisite("advanced-circuit", "angels-aluminium-smelting-1") --контроллер 2 под алюминий
paralib.bobmods.lib.tech.add_prerequisite("weapon-shooting-speed-2", "logistic-science-pack") --скорострельность 2 под зеленые банки
paralib.bobmods.lib.tech.add_prerequisite("weapon-shooting-speed-3", "military-science-pack") --скорострельность 3 под военные банки
paralib.bobmods.lib.tech.add_prerequisite("stronger-explosives-2", "military-science-pack") --урон гранат 2  под военные банки
paralib.bobmods.lib.tech.add_prerequisite("weapon-shooting-speed-6", "utility-science-pack") --скорострельность 6 под утилити банки
paralib.bobmods.lib.tech.add_prerequisite("follower-robot-count-3", "chemical-science-pack") --боевых роботов под синие банки
paralib.bobmods.lib.tech.add_prerequisite("stronger-explosives-3", "chemical-science-pack") --урон гранат 3  под военные банки
if data.raw.technology["angels-stone-smelting-4"] then
	paralib.bobmods.lib.tech.set_science_packs("angels-stone-smelting-4", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "chemical-science-pack", 1 },
		{ "production-science-pack", 1 },
	}) --меняем цену на цемент 4
	data.raw.technology["angels-stone-smelting-4"].unit.count = 200 --меняем цену на цемент 4
end
if data.raw.technology["angels-cobalt-casting-2"] then
	paralib.bobmods.lib.tech.set_science_packs("angels-cobalt-casting-2", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "chemical-science-pack", 1 },
		{ "production-science-pack", 1 },
	}) --фиолетовая наука как у angels-cobalt-smelting-2 (тир 2)
end
paralib.bobmods.lib.tech.add_prerequisite("angels-metallurgy-4", "processing-unit") -- Промышленная металлургия 4 под Продвинутую электронику 2
paralib.bobmods.lib.tech.add_prerequisite("angels-strand-casting-1", "angels-stone-smelting-1") -- Машины непрерывного литья 1 под кирпичи 1
paralib.bobmods.lib.tech.add_prerequisite("angels-brass-smelting-1", "angels-ore-floatation") -- Латунь под Гидропромывку 1
paralib.bobmods.lib.tech.add_prerequisite("angels-metallurgy-3", "angels-ore-leaching") -- Промышленную металлургию 3 под Химическую обработку руды(кристаллы)
paralib.bobmods.lib.tech.add_prerequisite("modules", "angels-gold-smelting-1") -- Модули под Золото!
if data.raw.technology["modules"] then
	paralib.bobmods.lib.tech.set_science_packs("modules", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "chemical-science-pack", 1 },
	}) --модули теперь за синие банки (как и должно быть)
end
for _, tier1_module in ipairs({ "speed-module", "efficiency-module", "productivity-module" }) do
	if data.raw.technology[tier1_module] then
		paralib.bobmods.lib.tech.set_science_packs(tier1_module, {
			{ "automation-science-pack", 1 },
			{ "logistic-science-pack", 1 },
			{ "chemical-science-pack", 1 },
		}) --tier-1 модули за синие банки, иначе цена ниже их пререквизитов (gold-smelting-1 / metallurgy-3)
	end
end
if data.raw.technology["bob-drills-2"] then
	paralib.bobmods.lib.tech.set_science_packs("bob-drills-2", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "chemical-science-pack", 1 },
	}) --синие банки для буров мк3
end
if data.raw.technology["bob-area-drills-2"] then
	paralib.bobmods.lib.tech.set_science_packs("bob-area-drills-2", {
		{ "automation-science-pack", 1 },
		{ "logistic-science-pack", 1 },
		{ "chemical-science-pack", 1 },
	}) --синие банки для буров мк3
end
paralib.bobmods.lib.tech.add_prerequisite("refined-flammables-4", "utility-science-pack") -- Высокотемпературная переработка сырья под правильные банки
paralib.bobmods.lib.tech.add_prerequisite("advanced-uranium-processing-1", "utility-science-pack") -- Продвинутая переработка урана 1 под правильные банки
paralib.bobmods.lib.tech.set_science_packs("warehouse-logistics-research-2", {
	{ "automation-science-pack", 1 },
	{ "logistic-science-pack", 1 },
	{ "chemical-science-pack", 1 },
	{ "bob-advanced-logistic-science-pack", 1 },
}) --Складская логистика 2 делаем правильные банки

paralib.bobmods.lib.tech.remove_recipe_unlock("lamp", "deadlock-large-lamp") --лампы
paralib.bobmods.lib.tech.remove_recipe_unlock("lamp", "deadlock-floor-lamp") --лампы
paralib.bobmods.lib.tech.add_recipe_unlock("electronics", "deadlock-large-lamp") --лампы
paralib.bobmods.lib.tech.add_recipe_unlock("electronics", "deadlock-floor-lamp") --лампы
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-water-treatment", "angels-liquifier") --убираем второй разжижитель
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-iron-smelting-1", "angels-iron-gear-wheel-stack-casting") --убираем заготовки из 1 расплавки
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-iron-smelting-1", "angels-iron-gear-wheel-stack-converting") --убираем заготовки из 1 расплавки
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-iron-smelting-2", "angels-iron-gear-wheel-stack-casting-fast") --убираем заготовки из 2 расплавки
paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-casting-2", "angels-iron-gear-wheel-stack-casting") --заготовки во 1 литье железа
paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-casting-2", "angels-iron-gear-wheel-stack-converting") --заготовки во 1 литье железа
paralib.bobmods.lib.tech.add_recipe_unlock("angels-iron-casting-3", "angels-iron-gear-wheel-stack-casting-fast") --заготовки шестеренок в 2  литье железа
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-steel-smelting-1", "angels-steel-gear-wheel-stack-casting") --убираем заготовки шестеренок из 1 стали
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-steel-smelting-1", "angels-steel-gear-wheel-stack-converting") --убираем заготовки шестеренок из 1 стали
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-steel-smelting-2", "angels-steel-gear-wheel-stack-casting-fast") --убираем заготовки шестеренок из 2 стали

paralib.bobmods.lib.tech.add_recipe_unlock("angels-steel-smelting-2", "angels-steel-gear-wheel-stack-casting") --рецепты заготовок во 2 сталь
paralib.bobmods.lib.tech.add_recipe_unlock("angels-steel-smelting-2", "angels-steel-gear-wheel-stack-converting") --рецепты заготовок во 2 сталь

paralib.bobmods.lib.tech.add_recipe_unlock("angels-steel-smelting-3", "angels-steel-gear-wheel-stack-casting-fast") --рецепты заготовок во 3 сталь

paralib.bobmods.lib.tech.remove_recipe_unlock("angels-ore-floatation", "bob-silver-plate") --удаление простого рецепта серебра

--ремонт рецепта материнской бактерии (AKMF)
if data.raw["recipe"]["bacterial-growth-seed-cultivation-2"] then
	bobmods.lib.recipe.set_category("bacterial-growth-seed-cultivation-2", "angels-advanced-chemistry") -- Factorio 2.1: categories[1]
end

paralib.bobmods.lib.tech.add_recipe_unlock("angels-sodium-processing-2", "Calcium-chloride-Calcium-carbonate")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-bio-processing-red", "Calcium-carbonate-Calcium-sulfate")

-- Tech-unlocks для pipe-casting/alloy-rolls перенесены в
-- prototypes/angels-smelting-extended-port.lua (единый файл порта).

--Рокировка рецептов нитинольных труб (AKMF)
paralib.bobmods.lib.tech.add_recipe_unlock("angels-nitinol-smelting-1", "bob-copper-tungsten-pipe")
paralib.bobmods.lib.tech.remove_recipe_unlock("bob-nitinol-processing", "bob-copper-tungsten-pipe")
paralib.bobmods.lib.tech.add_recipe_unlock("angels-nitinol-smelting-1", "bob-copper-tungsten-pipe-to-ground")
paralib.bobmods.lib.tech.remove_recipe_unlock("bob-nitinol-processing", "bob-copper-tungsten-pipe-to-ground")

--Для сборщика электроники нужны фиол. манипуляторы (AKMF)
paralib.bobmods.lib.tech.add_prerequisite("bob-electronics-machine-3", "bob-turbo-inserter")

--Финальный Ремонт дерева исследований
paralib.bobmods.lib.tech.remove_prerequisite("radar", "electronics") --фикс радара
-- paralib.bobmods.lib.tech.add_prerequisite ("radar", "bob-electricity") --фикс радара
paralib.bobmods.lib.recipe.set_ingredients("radar", {
	{ type = "item", name = "electric-motor", amount = 12 },
	{ type = "item", name = "bob-basic-circuit-board", amount = 20 },
	{ type = "item", name = "stone-brick", amount = 20 },
	{ type = "item", name = "iron-plate", amount = 20 },
}) --фикс радара
-- Насадки MK3 и MK4 открывает обычная ветка Bob с нумерацией +1.
-- При отключённых площадных бурах их исследований и предка шахты нет.
do
	local area = settings.startup["bobmods-mining-areadrills"]
	if not area or area.value then
		for _, pair in ipairs({{"bob-area-drills-2", "bob-drills-3"}, {"bob-area-drills-3", "bob-drills-4"},
			{"rocket-silo", "bob-area-drills-3"}}) do
			if data.raw.technology[pair[1]] and data.raw.technology[pair[2]] then
				paralib.bobmods.lib.tech.add_prerequisite(pair[1], pair[2])
			end
		end
	end
end
paralib.bobmods.lib.tech.add_prerequisite("bob-battery-3", "angels-powder-metallurgy-5") --Аккумулятор 3 поставить под Порошковая металлургия 4
paralib.bobmods.lib.tech.remove_recipe_unlock("bob-advanced-processing-unit", "intelligent-io") -- Интеллектуальное арифметико-логическое устройство под Квантовые модули 1
paralib.bobmods.lib.tech.add_recipe_unlock("bob-god-module", "intelligent-io") -- Интеллектуальное арифметико-логическое устройство под Квантовые модули 1
paralib.bobmods.lib.tech.add_prerequisite("hiend_train", "bob-fluid-wagon-3") -- привязать магнитный локомотив и вагоны к вагонам и цистернам мк3
paralib.bobmods.lib.tech.add_prerequisite("angels-water-chemistry-2", "angels-thorium-power") -- привязать дейтериевую энергетику к ториевой энергетике Angel's
paralib.bobmods.lib.tech.add_prerequisite("extremely-advanced-rocket-payloads", "space-lab") -- Привязать КОсмический челнок к Космическая лаборатория (Данные с космической станции недоступны)
paralib.bobmods.lib.recipe.add_ingredient("offshore-pump", { type = "item", name = "offshore-mk0-pump", amount = 2 }) -- к Электрический береговой насос добавляем Твердотопливный береговой насос 2 штуки

--###############################################################################################
--Финальный Ремонт дерева исследований от ЮШРАКА прости Господи
paralib.bobmods.lib.tech.add_prerequisite("physical-projectile-damage-2", "logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("physical-projectile-damage-3", "military-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("physical-projectile-damage-6", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("stronger-explosives-4", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("refined-flammables-4", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("laser-shooting-speed-5", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("follower-robot-count-5", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("inserter-capacity-bonus-5", "bob-advanced-logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("inserter-capacity-bonus-7", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("logistic-science-pack", "logistics")
paralib.bobmods.lib.tech.add_prerequisite("logistics", "electronics")
paralib.bobmods.lib.tech.add_prerequisite("chemical-science-pack", "engine")
paralib.bobmods.lib.tech.add_prerequisite("military-science-pack", "gun-turret")
paralib.bobmods.lib.tech.add_prerequisite("production-science-pack", "electric-engine")
paralib.bobmods.lib.tech.add_prerequisite("utility-science-pack", "nuclear-power")
paralib.bobmods.lib.tech.add_prerequisite("utility-science-pack", "logistics-3")
paralib.bobmods.lib.tech.add_prerequisite("advanced-circuit", "angels-sulfur-processing-2")
paralib.bobmods.lib.tech.add_prerequisite("braking-force-3", "bob-advanced-logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("braking-force-6", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("logistics-3", "bob-titanium-processing")
paralib.bobmods.lib.tech.add_prerequisite("research-speed-5", "production-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("research-speed-6", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("electric-energy-distribution-2", "concrete")
paralib.bobmods.lib.tech.add_prerequisite("effect-transmission", "concrete")
paralib.bobmods.lib.tech.add_prerequisite("electric-engine", "engine")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-speed-3", "bob-advanced-logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-speed-5", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-storage-2", "bob-advanced-logistic-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("worker-robots-storage-3", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("energy-shield-equipment", "electric-engine")
paralib.bobmods.lib.tech.add_prerequisite("battery-equipment", "electric-engine")
paralib.bobmods.lib.tech.add_prerequisite("fission-reactor-equipment", "bob-solar-panel-equipment-4")
paralib.bobmods.lib.tech.add_prerequisite("personal-roboport-equipment", "processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("mining-productivity-3", "production-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("mining-productivity-3", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("autonomous-space-mining-drones", "bob-drills-5") -- буры IV Beta 8 = bob-drills-5 (пачка 01)
paralib.bobmods.lib.tech.add_prerequisite("bob-nitinol-processing", "utility-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("bob-electronics-machine-2", "fast-inserter")
paralib.bobmods.lib.tech.add_prerequisite("bob-power-armor-3", "space-science-pack")
paralib.bobmods.lib.tech.add_prerequisite("aai-loader", "angels-steel-smelting-1")
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-ore-refining-3", "bob-titanium-processing")
paralib.bobmods.lib.tech.add_prerequisite("angels-advanced-ore-refining-4", "bob-advanced-processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("bob-speed-module-5", "bob-advanced-processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("bob-efficiency-module-5", "bob-advanced-processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("bob-productivity-module-5", "bob-advanced-processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("bob-pollution-clean-module-5", "bob-advanced-processing-unit")
paralib.bobmods.lib.tech.add_prerequisite("bob-pollution-create-module-5", "bob-advanced-processing-unit")

-- AAI owns the burner lab. Bob's optional burner phase can add a second
-- input and a different craft trigger. Do not rewrite unit research or a
-- different mod's trigger, including quality filters on the item.
do
	local automation = data.raw.technology["automation-science-pack"]
	local trigger = automation and automation.research_trigger
	local item = trigger and trigger.item
	if trigger and trigger.type == "craft-item" and data.raw.item["burner-lab"]
		and (type(item) == "table" and item.name or item) == "bob-burner-lab" then
		local copy = table.deepcopy(trigger)
		if type(item) == "table" then copy.item.name = "burner-lab" else copy.item = "burner-lab" end
		automation.research_trigger = copy
	end
	local lab = data.raw.recipe.lab
	for _, input in ipairs(lab and lab.ingredients or {}) do
		if (input.type or "item") == "item" and (input.name or input[1]) == "burner-lab" then
			bobmods.lib.recipe.remove_ingredient("lab", "bob-burner-lab", "item")
			break
		end
	end
end

-- add electric-motor recipe unlock to electricity tech
paralib.bobmods.lib.tech.add_recipe_unlock("electricity", "electric-motor")
paralib.bobmods.lib.tech.remove_recipe_unlock("electricity", "bob-copper-pipe")
paralib.bobmods.lib.tech.remove_recipe_unlock("electricity", "bob-copper-pipe-to-ground")

paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "pipe")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "pipe-to-ground")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "bob-copper-pipe")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "bob-copper-pipe-to-ground")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "bob-small-storage-tank")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "bob-small-inline-storage-tank")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "pipe-straight")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "pipe-junction")
paralib.bobmods.lib.tech.add_recipe_unlock("basic-fluid-handling", "pipe-elbow")

paralib.bobmods.lib.tech.remove_recipe_unlock("angels-fluid-control", "bob-small-storage-tank")
paralib.bobmods.lib.tech.remove_recipe_unlock("angels-fluid-control", "bob-small-inline-storage-tank")

paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "pipe")
paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "pipe-to-ground")
paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "pipe-straight")
paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "pipe-junction")
paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "pipe-elbow")
paralib.bobmods.lib.tech.remove_recipe_unlock("steam-power", "offshore-pump")
paralib.bobmods.lib.tech.add_recipe_unlock("steam-power", "steam-engine")

paralib.bobmods.lib.tech.remove_science_pack("steam-power", "logistic-science-pack")
paralib.bobmods.lib.tech.remove_prerequisite("steam-power", "logistic-science-pack")

paralib.bobmods.lib.tech.add_prerequisite("bob-steam-engine-2", "steam-power")

