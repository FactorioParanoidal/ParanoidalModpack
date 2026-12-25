require("removals.bob-sand-glass-processing")
require("tweaks.custom.space-exploration-tab") -- без SpaceXGAR2: ракетные предметы на вкладку, до меню
require("tweaks.entity.roboport")
require("tweaks.entity.add-liquid-to-mine-ores")
require("tweaks.entity.automatic-cursed-fmd") -- Automatic-Cursed-FMD 9.0.0: native drill filters.
require("tweaks.entity.construction-robots")
require("tweaks.entity.logistic-robots") -- скорость транспортных дронов как с Robot Attrition
require("tweaks.entity.unminable-robots") -- роботов нельзя снять рукой (Beta 8 UnminableBots)
require("tweaks.entity.alien-loot")
require("tweaks.entity.warfare")
require("tweaks.entity.pipes")
require("tweaks.entity.beacons") -- по маякам можно ходить
require("tweaks.entity.offshore-pumps")
require("tweaks.entity.assemblers")
require("tweaks.entity.furnaces")
require("tweaks.entity.recyclers") -- переработчики: энергия x10, recycler-1 1 слот модуля
require("tweaks.entity.fuel")
require("tweaks.entity.trains")
require("tweaks.entity.locomotive-fuel-efficiency") -- КПД топлива локомотивов по уровням
require("tweaks.entity.drills")
require("tweaks.entity.bio-mod")
require("tweaks.entity.belts")
require("tweaks.entity.boilers")
require("tweaks.entity.alert-arrow")
require("tweaks.entity.generators")
require("tweaks.entity.oberhaul-lab-power") -- 1.1 Oberhaul: энергия лабов (scienceoberhaul)
require("tweaks.entity.fluid-void")
require("tweaks.entity.gas-void")
require("tweaks.entity.wires")
require("tweaks.entity.nuke-cliffs")
require("tweaks.entity.tree-chopping-speed") -- рубка деревьев x3 быстрее
require("tweaks.entity.rocket-silo-construction-beta8") -- выбросы первой стадии шахты как в Beta 8

require("tweaks.item.personal-roboport")
require("tweaks.item.roboport")
require("tweaks.item.fuel")
require("tweaks.item.grouping")
require("tweaks.item.night-vision-descriptions") -- свои описания ПНВ MK2/MK3

require("tweaks.recipe.insert-mining-drill-bit")
require("tweaks.recipe.insert-structured-components")
require("tweaks.recipe.metallurgy")
require("tweaks.recipe.pumps")
require("tweaks.recipe.gems")
require("tweaks.recipe.module")
require("tweaks.recipe.poles") -- Изменение рецептов ЛЭП
require("tweaks.recipe.concrete")
require("tweaks.recipe.optera-warehouse-sort") -- Optera warehouse (6×6) и storehouse (3×3) — каждый одним рядом
require("tweaks.recipe.fuel")
require("tweaks.recipe.science-packs")
require("tweaks.recipe.warfare") -- рецепт artillery-turret: добавление artillery-turret-prototype (файл не был подключён при порте)
require("tweaks.recipe.repair-turret") -- Защитная башня (defence-tower-reforged): дорогой рецепт
require("tweaks.recipe.osha-containers") -- osha mini passive/storage: синхрон с большими (убрать лишний advanced-circuit)
require("tweaks.recipe.miles-bobs-expansion-port") -- MilesBobsExpansion2: восстановление богатых рецептов тиров 7-9/electronics 4-5 (1.1)
require("tweaks.recipe.inserter-cranes-port") -- Beta 8: цены кранов после перехода stack → bulk

require("tweaks.technology.metallurgy")
require("tweaks.technology.warfare")
require("tweaks.technology.pumps")
require("tweaks.technology.concrete")
require("tweaks.technology.fuel")
require("tweaks.technology.oberhaul-inserter-cost") -- 1.1 Oberhaul: дороже near/long/more-инсертер техи
require("tweaks.technology.factorissimo-recursion-clean") -- убираем пустой "+" эффект у factory-recursion-t1/t2
require("tweaks.technology.list-visible-levels") -- уровни с новыми зданиями/предметами видны в списке технологий и в поиске

require("tweaks.custom.main-menu-background")
require("tweaks.custom.terrain-graphics") -- белый бетон/дорожка, кирпичное покрытие дорожки, облака
require("tweaks.custom.map-gen-presets")
require("tweaks.custom.icons")
require("tweaks.custom.shortcut-icons")
require("tweaks.custom.selections")


require("removals.bio-modules") -- агромодули Angels вырезаны из сборки
require("removals.fishes")
require("removals.aai-medium-electric-pole")
require("removals.aai-basic-logistics")
require("removals.angels-valves") -- прячем Angels-flow-клапаны: заменены модом valves (inspector остаётся)

require("graphics.train.train_reskin") -- рескин поездов
-------------------------------------------------------------------------------------------------
require("final-fixes.technologies") -- Пожалуйста не добавляйте сюда новых записей. Поищите раздел в tweaks/technology или создайте там новый
require("final-fixes.recipies")-- Пожалуйста не добавляйте сюда новых записей. Поищите раздел в tweaks/recipe или создайте там новый
require("final-fixes.icon-size-fallback")
require("tweaks.recipe.angels-smelting-extended-port") -- частичный порт мода angels-smelting-extended из 1.1
require("tweaks.recipe.angels-wire-coil-insulated-port") -- port angels-wire-coil-insulated (1.1 ASE)
require("tweaks.recipe.angels-smelting-extended-gears-port") -- gear-wheel casting + dies (1.1 ASE ironworks)
require("tweaks.recipe.iron-rod-casting") -- отливка железных прутьев и связка прутьев (до graphics-atlas)
-- После final-fixes.recipies: там bi-bio-farm ещё заменяет старый stone-crushed на кирпич.
require("tweaks.recipe.bi2-fixes") -- Bio_Industries_2 регрессии (stone-crushed/solid-sand renamings)
require("tweaks.recipe.marathon-port") -- 1.1 marathon-баланс (порт из 1.1 in-game)
require("tweaks.recipe.teleporters-port") -- port 1.1 paranoidal teleporter cost
require("tweaks.custom.teleporters-hotkey") -- горячая клавиша поиска телепорта: CONTROL + F
require("tweaks.recipe.holographic-signs-port") -- gate hs_holo_sign behind circuit-network tech (1.1)

-- map-gen presets: на data-final-fixes, чтобы захватить autoplace-control'ы
-- любого мода, который их регистрирует в data-updates/data-final-fixes
-- (не только в data-stage).
require("prototypes.map-gen-presets")
require("removals.decoratives") -- «Без декораций»: после пресетов, чтобы вычистить и их ссылки

-- final aplying of override functions
angelsmods.functions.OV.execute()

require("tweaks.technology.energy-balance") -- ранняя энергетика без обработанного топлива и отдельной электрификации
require("tweaks.recipe.orphan-recipes") -- рецепты без открывающей технологии: unlock или hidden

-- molten-*-alloy-mixing/remelting не имеют recipe-name локали → "Unknown key" в 2.0
-- (icons-оверлей ломает авто-вывод). Берём имя из fluid-результата.
for name, recipe in pairs(data.raw.recipe) do
	if (name:match("^molten%-.*%-alloy%-mixing") or name:match("^molten%-.*%-remelting$"))
		and not recipe.localised_name then
		local fluid = recipe.results and recipe.results[1] and recipe.results[1].name
		if fluid then
			recipe.localised_name = { "fluid-name." .. fluid }
		end
	end
end

-- 1.1 micro-final-fix: правим angels*-crushed-smelting in-place (после OV.execute,
-- чтобы OV не перезатёр). bob-*-plate остаётся скрыт силами angelssmelting.
local function patch_crushed_smelting(recipe_name, crushed_name, plate_name)
    local r = data.raw.recipe[recipe_name]
    if not r then return end
    r.energy_required = 20
    r.ingredients = { { type = "item", name = crushed_name, amount = 7 } }
    r.results = {
        { type = "item", name = plate_name, amount = 4 },
        { type = "item", name = "angels-slag", amount = 3 },
    }
    r.main_product = plate_name
    r.localised_name = { "item-name." .. plate_name }
end

-- свинец (Rubyte / ore5), олово (Bobmonium / ore6)
patch_crushed_smelting("angels-ore5-crushed-smelting", "angels-ore5-crushed", "bob-lead-plate")
patch_crushed_smelting("angels-ore6-crushed-smelting", "angels-ore6-crushed", "bob-tin-plate")

-- Отключить raw-ore дубликаты (появились в 2.0; в 1.1 их не было)
for _, name in ipairs({ "angels-ore5-smelting", "angels-ore6-smelting" }) do
    if data.raw.recipe[name] then
        data.raw.recipe[name].enabled = false
        data.raw.recipe[name].hidden = true
    end
end

-- Oberhaul refining-port (после OV.execute, чтобы OV не перезатёр изменения).
require("tweaks.recipe.oberhaul-refining-port")

-- 1.1-цены лестницы лент поверх стока Bob+Angels
require("tweaks.recipe.belt-tier-cost")

-- Oberhaul petrochem-port (petrochemchange, 1.1)
require("tweaks.recipe.oberhaul-petrochem-port")

-- Oberhaul gems-port (gems2 огранка + gems ликвефакция, 1.1)
require("tweaks.recipe.oberhaul-gems-port")

-- Oberhaul solar-port (bobssolar: ×4 тиры панелей/аккумуляторов, 1.1)
require("tweaks.recipe.oberhaul-solar-port")

-- Oberhaul module-port (эффекты + слоты модулей, 1.1; цена — отдельно)
require("tweaks.recipe.oberhaul-module-port")
require("removals.erp-without-spacex") -- без SpaceX: от ERP остаются шаттлы, капсулы и фабрикатор
require("tweaks.technology.science-foundation-beta8")
require("tweaks.recipe.science-foundation-beta8")
require("tweaks.technology.electronics-science-beta8")
require("tweaks.recipe.bi-science-beta8")
require("tweaks.technology.early-electronics-beta8")
require("tweaks.recipe.early-electronics-beta8")
require("tweaks.recipe.early-supply-beta8")
require("tweaks.technology.red-green-infrastructure-beta8")
require("tweaks.recipe.red-green-infrastructure-beta8")
require("tweaks.technology.angels-early-beta8")
require("tweaks.recipe.angels-early-beta8")
require("tweaks.recipe.gems-beta8")
require("tweaks.entity.early-fluid-compatibility-beta8")
require("tweaks.technology.bio-growing-beta8")
require("tweaks.recipe.bio-growing-beta8")
require("tweaks.technology.bio-processing-beta8")
require("tweaks.recipe.bio-processing-beta8")
require("tweaks.technology.cracking-beta8")
require("tweaks.recipe.cracking-beta8")
require("removals.bio-extras-beta8")
require("tweaks.technology.military-beta8")
require("tweaks.recipe.military-beta8")
require("tweaks.recipe.warehouse-beta8")
require("tweaks.technology.chemistry-remainder-beta8")
require("tweaks.recipe.chemistry-remainder-beta8")
require("tweaks.recipe.fish-keeping-beta8")
require("tweaks.recipe.pure-ore-smelting-beta8")
require("tweaks.recipe.pure-tin-lead-beta8")
require("tweaks.recipe.fish-buildings-beta8")
require("tweaks.technology.fish-buildings-beta8")
require("tweaks.recipe.advanced-electronics-beta8")
require("tweaks.technology.advanced-electronics-beta8")
require("tweaks.technology.air-filter-beta8")
require("tweaks.item.gems-menu-beta8")
require("tweaks.recipe.nitrogen-remainder-beta8")
require("tweaks.technology.nitrogen-remainder-beta8")
require("tweaks.recipe.ammo-finite-beta8")
require("tweaks.technology.ammo-finite-beta8")
require("tweaks.recipe.inserter-merge-beta8")
require("tweaks.technology.inserter-merge-beta8")
require("tweaks.recipe.cobalt-components-beta8")
require("tweaks.recipe.platforms-logistics-beta8")
require("tweaks.technology.platforms-logistics-beta8")
require("tweaks.recipe.sodium-beta8")
require("tweaks.technology.sodium-beta8")
require("tweaks.recipe.equipment-erp-beta8")
require("tweaks.technology.equipment-erp-beta8")
require("prototypes.heavy-armor-beta8")
require("tweaks.item.w93-thermal-link-beta8")
require("prototypes.rcu-beta8")
require("tweaks.recipe.rcu-consumers-beta8")
require("tweaks.recipe.mirv-silo")
require("tweaks.technology.rcu-consumers-beta8")
require("tweaks.recipe.late-biology-beta8")
require("tweaks.technology.late-biology-beta8")

-- angelspetrochem 2.0.2 ретайрнул angels-liquid-sulfuric-acid → базовый sulfuric-acid.
-- Перенаправляем рецепты, ещё ссылающиеся на мёртвый флюид.
for _, recipe in pairs(data.raw.recipe) do
	for _, list in ipairs({ recipe.ingredients or {}, recipe.results or {} }) do
		for _, item in pairs(list) do
			if item.name == "angels-liquid-sulfuric-acid" then
				item.name = "sulfuric-acid"
			end
		end
	end
end

-- Beta 8 start, after late overrides; preserve current machinery and agreed exceptions.
require("prototypes.torch-beta8")
require("tweaks.recipe.start-menu-beta8")
require("tweaks.custom.crafting-menu-beta8")
require("tweaks.item.angels-components-group") -- целые строки Angel's во вкладку «Компоненты»
require("tweaks.recipe.lamp-components")
require("tweaks.technology.lamp-unlocks")
require("tweaks.entity.assembler-ingredient-descriptions")
require("tweaks.entity.ore-sorting-bootstrap")
require("tweaks.recipe.frame-metallurgy-beta8")
require("tweaks.technology.frame-metallurgy-beta8")

-- Capture category membership here, before later recipe/prototype replacements; do not change stacks.
if mods["paranoidal-stack-sizes"] then
    require("__paranoidal-stack-sizes__/selection").capture(data.raw)
end
require("tweaks.custom.barrel-port") -- Capacity, recipes and fuel only; stack sizes are finalized by the service mod.
-- Модульный порт ниже уже содержит итоговые партии Beta 8.
require("prototypes.modules-beta8")
-- После восстановления модульных рецептов, масштабирования партий и OV.execute.
require("tweaks.recipe.platinum-wire")
require("tweaks.technology.platinum-wire")
require("tweaks.custom.super-labs-beta8") -- Отдельные Гиг-лаба и Гипер-лаба; параметры Beta 8.
require("tweaks.entity.space-data-labs") -- Космические данные принимает только центр обработки данных.
require("tweaks.item.titanium-icon") -- После reskins и поздних копирований иконок.
require("tweaks.item.motor-icon") -- Иконка мотора Beta 8 вместо новой AAI 2.0.
-- После финальных скоростей лент, стоимости AAI, restack, flowfix и OV.execute.
require("prototypes.electric-loaders")
require("prototypes.loader-shells")
-- После финальных скоростей лент и всех копий графики лент (погрузчики, Factorissimo, Subterranean).
require("tweaks.entity.prismatic-belts-sync")
-- После всех правок технологий: возврат триггерных исследований на цену банок Beta 8.
require("tweaks.technology.action-research-beta8")
-- После всех восстановлений дерева: согласованные зависимости материалов и компонентов.
require("tweaks.technology.material-component-gates")
require("tweaks.technology.disabled-zinc-prerequisites")
require("tweaks.technology.bronze-axe-beta8")
require("tweaks.technology.electricity-poles-beta8")
require("tweaks.technology.wood-phosphorus-beta8")
require("tweaks.technology.boiler-2-beta8")
require("tweaks.technology.fluid-barrels-beta8")
require("tweaks.technology.steam-engine-2-beta8")
require("tweaks.technology.heat-pipe-1-beta8")
require("tweaks.technology.scattergun-prerequisite-beta8")
require("tweaks.technology.boiler-inserter-prerequisites-beta8")
require("prototypes.seafloor-pumps.integration")
-- Hide both legacy pumps before retiring their unlocks in one pass. Keep
-- shared effect lists intact for any earlier holders of those lists.
do
    local retired = {
        [require("removals.angels-sea-pump")] = true,
        [require("removals.angels-ground-water-pump")] = true,
    }
    for _, technology in pairs(data.raw.technology) do
        local effects = technology.effects
        if effects then
            for i = #effects, 1, -1 do
                local effect = effects[i]
                if effect.type == "unlock-recipe" and retired[effect.recipe] then table.remove(effects, i) end
            end
        end
    end
end
-- После всех копий насосов и скрытия морского насоса Angels.
require("tweaks.entity.landfill-pumps")
require("tweaks.recipe.nickel-ammo-beta8-port")
-- После OV и всех производителей/потребителей: Bob-смола → BI-смола в банке.
require("tweaks.item.unify-resin")
-- Только согласованные иконки: после Reskins и намеренных замен титана/смолы.
require("tweaks.custom.bobicons-beta8")
-- Согласованная первая вкладка Beta 8; неразобранные рецепты пока отдельно.
require("tweaks.custom.logistics-menu-beta8")
-- Вторая вкладка: согласованные ряды Bob, без отдельных filter-дублей.
require("tweaks.custom.bob-logistics-menu-beta8")
-- Названия и иконки вкладок «Хранение и электросеть» / «Логистика».
require("tweaks.custom.logistics-tab-names")
-- Третья вкладка: логика Beta 8 с согласованными устройствами 2.0.
require("tweaks.custom.circuit-menu-beta8")
-- Четвёртая вкладка: возвращённый «Транспорт» Beta 8.
require("tweaks.custom.transport-menu-beta8")
-- Полный возврат пяти жидкотопливных котлов Beta 8; после OV/баланса, до меню.
require("prototypes.fluid-boilers-beta8")
require("removals.fluid-boilers-2")
-- Пятая вкладка: производство Beta 8 с сохранением новых устройств 2.0.
require("tweaks.custom.production-menu-beta8")
-- Шестая вкладка: модули сразу после производства, как в Beta 8.
require("tweaks.custom.modules-menu-beta8")
-- Седьмая вкладка: тематические блоки компонентов, иконки соответствий Beta 8.
require("tweaks.custom.components-menu-beta8")
-- После компонентов: отдельный Bob, оружие/оборона и оборудование по назначению.
require("tweaks.custom.bob-combat-menu-beta8")
-- Самоцветы и личное снаряжение; транспортные робопорты остаются в технике Angels.
require("tweaks.custom.gems-equipment-menu-beta8")
-- Переработка ресурсов и металлургия: только ряды рецептов и согласованные иконки.
require("tweaks.custom.refining-smelting-menu-beta8")
-- Отливка и водоочистка: компактные семейства, без изменения рецептур и механики.
require("tweaks.custom.casting-water-menu-beta8")
-- После меню литья: расплав хрома и марганца из черновых слитков (issue #401).
require("tweaks.recipe.chrome-manganese-molten")
-- Здания смесителя: загрязнение, улучшения, буфер, графика и звук 2.0.0 (issue #401).
require("tweaks.entity.alloy-mixer-2-0")
-- Нефтехимия и разливка: смысловые ряды и пары наполнения/опорожнения, только меню.
require("tweaks.custom.petrochem-fluid-menu-beta8")
-- Производство, транспортное оборудование и общий космос: только размещение рецептов.
require("tweaks.custom.production-space-menu")
-- Единый размер и верхний правый угол метки освещения, после замен иконок меню.
require("tweaks.custom.lighted-pole-icons")
-- Точечные исключения по скриншотам: согласованные основы иконок, метки способов сохраняются.
require("tweaks.custom.recipe-presentation")
-- После всех правок меню: иконка рецепта — эталон для однозначного предмета.
require("tweaks.custom.recipe-item-icon-sync").apply(data.raw, defines.prototypes.item, log)
-- Та же группировка для предметов, жидкостей и Factoriopedia; раскладка рецептов сохраняется.
require("tweaks.custom.recipe-product-menu-sync").apply(data.raw, defines.prototypes, log)
-- Согласованные иконки предметов по рецептам; после общих синхронизаторов, чтобы их не перезаписали.
require("tweaks.custom.recipe-presentation-items")
-- Строки Yuoki во вкладки сборки, пустые вкладки Yuoki удаляются; после синхронизаций меню и иконок.
require("tweaks.custom.yuoki-menu")
-- Руда везде как на земле: слои старых иконок руд в составных иконках → иконка Beta 8 предмета.
require("tweaks.custom.ore-icon-layers-beta8")
-- Цвета исследований жидкостей согласованы с восстановленными иконками резервуаров.
require("tweaks.technology.fluid-handling-colors")
-- Только обычная деревянная труба: без стрелок и прохода сквозь сплошной ряд.
require("tweaks.entity.wood-pipe")
-- После восстановления дерева: материалы у предков и единый паровой крекинг I.
require("tweaks.technology.early-material-prerequisites")
require("tweaks.technology.machine-recipe-unlocks")
require("tweaks.technology.steam-cracking-merge")
require("tweaks.technology.approved-beta8-icons") -- Согласованные изображения исследований; без модулей.
require("tweaks.technology.module-research-cleanup") -- Остаточная цепочка Bob 2.0 и оформление компонентов Beta 8.
-- Новая платиновая цепочка и согласованные производственные связи, после поздних замен дерева.
require("prototypes.platinum-components")
require("tweaks.technology.platinum-magnesium-integration")
-- Согласованная пачка fix_tree4: поздние альтернативы следуют за оборудованием и сырьём.
require("tweaks.technology.production-chain-unlocks")
require("tweaks.technology.chemistry-chain-unlocks")
require("removals.steam-inserter-recipe")
require("tweaks.technology.redundant-recipe-unlocks") -- Только избыточные открытия, после восстановления дерева.
-- Смешивание расплавов: новые двойники, тиры и открытия в технологиях смесителя (issue #401).
require("tweaks.recipe.alloy-mixing-molten")
-- «Изготовление сплавов» перед «Улучшенным сплавлением бронзы 1»: после всех правок связей дерева.
require("tweaks.technology.alloy-bronze-swap")
require("tweaks.entity.character-light-beta8") -- Фонарь персонажа из Beta 8, после AAI.
require("tweaks.entity.beta8-visual-models") -- Модели сундука и малых автоматов IV-V, после Reskins/Miles.
require("tweaks.entity.comb-beta8") -- Графика комбинаторов BiusArt (comb) из Beta 8, до icon-markers.
require("tweaks.item.ammo-stats-1_1") -- Боеприпасы 1.1; скриптовые интеграции 2.0 сохраняются.
require("tweaks.entity.turret-stats-1_1")() -- Финальные характеристики оснований 1.1; без правок Hero.
require("tweaks.entity.w93-modular-turrets") -- W93: улучшение MK1 -> MK2, без огня по своим у луча MK2 и осколков.
require("tweaks.technology.ironworks-icons") -- Согласованные шестерни I–V, до наложения маркеров.
require("tweaks.technology.approved-icons") -- Согласованные иконки исследований без номеров, до icon-markers.
require("tweaks.recipe.pumpjacks-1_1")
require("tweaks.entity.mining-stats-1_1")
require("tweaks.entity.pumps-stats-1_1")
require("tweaks.entity.space-age-pumps") -- после фильтра «вода»: с Космической эпохой насос качает жидкость клетки
require("tweaks.entity.machinery-stats-1_1")
require("tweaks.entity.pumpjack-colors-1_1")
require("removals.area-mining-drill")
require("removals.uranium-mining") -- «Продвинутая добыча» убрана: mining-with-fluid даёт burner-mechanics
require("tweaks.technology.gems-beta8") -- Разделение ранних и поздних самоцветов перед оформлением технологий.
require("tweaks.technology.icon-markers") -- Уровни и значки веток на иконках технологий, после всех правок иконок.
-- Цена исследований Beta 8 (циклы, наука, время) после всех правок дерева; эффект эволюции считается ниже.
require("tweaks.technology.research-beta8")
require("tweaks.technology.missing-science-packs") -- недостающие основные пакеты после предшественников
-- Согласованная энергетика: после OV, restack, flowfix, меню и всех поздних замен.
require("tweaks.custom.energy-port")
require("features.flamethrower-fuels.data") -- Допуск и множители штатной струи после energy-port.
-- Погрузочные краны по пакетным манипуляторам своего цвета (решение 2026-11-06).
require("tweaks.entity.inserter-cranes")
-- Отдельный MK3 с собственным предметом и открытием на существующей технологии IV.
require("prototypes.electrowinning-cell-3-beta8")
-- Согласованный аудит зданий: итоговые скорости и слоты, после всех правок сборки.
require("tweaks.entity.building-speed-slots-1_1")
require("tweaks.entity.building-module-compatibility-1_1")
require("tweaks.entity.big-lab")
-- Эстакадные рельсы (только при включённом elevated-rails): тиры опор и кабель в опорах.
require("tweaks.custom.elevated-rail-supports")
-- Пачка 01 «До синей науки» (решение пользователя): после flowfix, меню и правок дерева.
require("tweaks.recipe.batch01-blue-beta8")
require("tweaks.recipe.batch02-blue-beta8")
require("tweaks.recipe.batch03-rest-beta8")
require("tweaks.recipe.casting-batches")
-- Биопереработка: ранние фрукты, затем усилитель и отдельные линии цветных артефактов.
require("tweaks.recipe.bio-progression")
require("tweaks.technology.bio-progression")
-- После синхронизаторов меню: иконка конвертации не заменяет иконку средней опоры.
require("tweaks.recipe.iron-pole-upgrade")
-- Ветка Space Age (ПР-079): Мулуна — ворота системы, звёздные карты, детали других планет в пакетах и домашние цепочки в
-- заводах планет; до цен (пакеты планет x5).
require("tweaks.custom.space-age-weaving")
require("tweaks.recipe.space-age-prices") -- ветка Space Age: цены планет и космоса по правилам Paranoidal (ПР-078), до переработки
require("tweaks.custom.locale-overrides")
require("tweaks.technology.research-descriptions")
-- Зенитные турели 1–3: копии снайперских после всех правок характеристик, рецептов и дерева; до переработки.
require("prototypes.anti-air-turret")
-- Пожарная турель (вода, защита от пожаров; код и прототипы — paranoidal-flammable-fluids): до пересборки переработки.
if mods["paranoidal-flammable-fluids"] then
	require("__paranoidal-flammable-fluids__/prototypes/fire-safety-turret")
end
-- Ветка качества: ранний модуль качества и тиры из двух предыдущих (до пересборки переработки).
require("tweaks.recipe.quality-modules")
require("tweaks.technology.gem-consumer-prerequisites") -- После переноса открытий схем качества.
require("tweaks.technology.repeated-prerequisites") -- Проверенные повторы после сборки веток науки и качества.
-- Пластина из слитка в печи (лестница качества): до anti-exploit и пересборки переработки.
require("tweaks.recipe.ingot-plate-smelting")
-- Слоты модулей АМ7–9 и электронных сборщиков 4–5 (лестница качества).
require("tweaks.entity.quality-ladder-module-slots")
-- Закрытие схем бесплатных ресурсов и энергии: после всех правок рецептов и машин, до пересборки переработки.
require("tweaks.custom.anti-exploit")
-- paranoidal-true-nukes: дубли ядерного и огненного оружия Bob/Clowns удалены, «Простое атомное оружие» перед «Атомной бомбой».
-- До пересборки переработки: она строит рецепты по итоговому списку предметов.
require("removals.nuclear-duplicates")
require("tweaks.technology.true-nukes")
require("tweaks.item.true-nukes-carriers") -- Носители мода: ускорение ракет, артснаряды и мины как у исходных после Beta 8.
-- После всех правок рецептов: удалить закрытые ветки, объединить песок AAI/Angels и пересобрать переработку Quality.
require("tweaks.custom.quality-recycling-refresh")
-- Генерация рыбы: только Луч Санты, в 5 раз реже.
require("tweaks.custom.fish-santa-only")
-- Множители загрязнения топлива Beta 8 (уголь, кокс, твёрдое/ракетное топливо и др.).
require("tweaks.custom.fuel-emissions-beta8")
-- Compatibility fixes kept outside the original Bob/utility mod packages.
require("tweaks.custom.upstream-prototype-fixes")
require("tweaks.custom.hero-shortcut")
-- Очистка Факториопедии: после всех правок, создающих и копирующих прототипы.
require("removals.factoriopedia-cleanup")
-- Все видимые получаемые жидкости — тематическими рядами во вкладку «Жидкости»; после скрытий очистки.
require("tweaks.custom.fluids-tab").apply(data.raw, log)
-- Вкладка «Враги» (выбор приоритетных целей турели): видимые враги рядами по категориям; после очистки Факториопедии.
require("tweaks.custom.enemies-tab").apply(data.raw, log)
-- Компактное окно «Создание»: слияние однотипных строк и скрытие бочек; после всех раскладок меню.
require("tweaks.custom.crafting-menu-compaction")
-- «Советы и подсказки» о железной дороге: здесь, а не в data.lua, — технологии модов поездов
-- (спарка, электровозы), на которые ссылаются уведомления, к этому этапу уже есть.
require("prototypes.tips-and-tricks.railway.railway")
-- Из «Советов и подсказок» остаются только перечисленные категории (своё и сверенное с модами).
require("removals.tips-and-tricks")
-- Картинка на конвейере/земле = итоговая иконка у согласованных сплавов и деталей; после всех замен иконок.
require("tweaks.item.pictures-follow-icon")
-- Factorio 2.1: отражение (F/V) всех машин с трубами, как в 2.0 (решение D30 «А»).
require("tweaks.entity.crafting-machine-mirroring")
-- Factorio 2.1: спаунеры как в 2.0 — радиус и шаг появления ванили 2.0, без кислотного облака (решение G2 «А»).
require("tweaks.entity.spawners-2-0")
-- Factorio 2.1: у вагонов нет max_speed — поезд идёт со скоростью своих локомотивов (решение G22 «А»).
require("tweaks.entity.wagon-max-speed-2-1")
-- Ветка Space Age: иконки утилизации жидкостей Мараксиса = итоговые иконки жидкостей; до атласа.
require("tweaks.custom.maraxsis-void-icons")
-- Атласы, локальные иконки Reskins и освобождение эффектов снятых с игры машин.
require("tweaks.custom.graphics-atlas")
-- Собственные изображения поверх оригинальных пакетов Reskins; после сравнения путей атласа.
require("tweaks.custom.reskins-overrides")
-- Метки сырья только на рецептах: после синхронизаций предметов, energy-port и замен графики.
require("tweaks.custom.recipe-source-marks").apply(data.raw)
require("tweaks.technology.inserter-capacity-cost") -- цена бонуса грузоподъёмности II–IV
-- Рецепты не показываются в окне выбора сигнала (настройка paranoidal-recipe-signals-visible); после всех созданий рецептов.
require("tweaks.custom.recipe-signal-labels")
require("tweaks.custom.recipe-signals-hidden")
-- Карточки элементов C2: окончательный владелец после Reskins, атласа и прежних замен.
require("tweaks.technology.chemical-elements")
-- The Beast copies the original machine graphics before applying the indicator style.
if not mods["Paranoidal-Protomolecule-Beast"] then
    require("tweaks.entity.bottleneck-indicators")
end
-- With IC installed, its final pass also covers the workshop, silhouettes and mode twins.
if not mods["ic-more-qualities"] then
    require("tweaks.custom.graphics-static-animation").apply(data.raw, log)
end
-- Копируем уже настроенный и перекрашенный бак, оставляя старый прототип для сохранений.
require("features.gas-reservoir.data")
if mods["paranoidal-sound"] then require("tweaks.custom.vehicle-impacts") end
require("tweaks.custom.ambient-fluid-temperatures") -- After the fluid and barrel recipe overrides.
require("tweaks.custom.production-tooltips") -- Descriptions use the final recipes.
-- Этот require ВСЕГДА ПОСЛЕДНИЙ: не переносить и не добавлять код ниже.
-- Все новые правки размещать выше: здесь фиксируются иконка и последнее место эффекта эволюции.
require("tweaks.technology.research-evolution-icon")
