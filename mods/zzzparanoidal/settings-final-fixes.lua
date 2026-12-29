local function required_setting(kind, name)
    local bucket = data.raw[kind]
    return assert(bucket and bucket[name], "Настройка мода data.raw['" .. kind .. "']['" .. name .. "'] не существует!")
end

local function set_settings_default_value(settings_type, settings_name, settings_default_value)
    if not settings_type or type(settings_type) ~= "string" or not settings_name or type(settings_name) ~= "string" then
        error(
            "settings_type "
            .. tostring(settings_type)
            .. " settings_name "
            .. tostring(settings_name)
            .. " имеет неверную сигнатуру!"
        )
    end
    if
        type(settings_default_value) == "table"
        or type(settings_default_value) == "function"
        or type(settings_default_value) == "thread"
        or type(settings_default_value) == "userdata"
    then
        error("Значение по умолчанию должно иметь примитивный тип, например boolean, string или number")
    end
    required_setting(settings_type, settings_name).default_value = settings_default_value
    log(
        "setting data.raw['"
        .. settings_type
        .. "']['"
        .. settings_name
        .. "'].default_value to "
        .. tostring(settings_default_value)
    )
end

--helmod - КАЖДЫЙ САМ НАСТРАИВАЕТ ПОД СЕБЯ, если использует. СТАНДАРТНЫХ НАСТРОЕК НЕТ!
--shortcuts - КАЖДЫЙ САМ НАСТРАИВАЕТ ПОД СЕБЯ, если использует. СТАНДАРТНЫХ НАСТРОЕК НЕТ!
--runtime.global влияют на всю карту
-- руины: значения по умолчанию задаёт сам paranoidal-ruins (зона 400, шансы 0.01875 / 0.0075 / 0.001875)
-- Blueprint Sandboxes: по умолчанию отдельная сила, как в 1.x. При "none" статистика силы общая,
-- а вехи, достижения и XP дополнительно фильтруют лаборатории. Это не смена сохранённого значения.
if mods["blueprint-sandboxes"] then
    set_settings_default_value("string-setting", "bpsb-isolation-level", "full")
end
-- Вехи (paranoidal-achievements, бывший Milestones): проверка раз в 10 секунд вместо 1 (решение
-- пользователя, нагрузка в простое). Веха обнаруживается с задержкой до ~11 с; в начатой игре может
-- остаться сохранённое значение. Тот же цикл читает статистику для скриптовых достижений.
if mods["paranoidal-achievements"] then
    set_settings_default_value("int-setting", "milestones_check_frequency", 600)
end
-- MIRV: автозапуск ракет по умолчанию выключен (решение пользователя).
if mods["MIRV2"] then
    set_settings_default_value("bool-setting", "mirv-auto-launch", false)
end
-- Rate Calculator: показывать энергопотребление выделенных зданий по умолчанию.
if mods["RateCalculator"] then
    set_settings_default_value("bool-setting", "rcalc-show-power-consumption", true)
end
-- Наноботы работают автоматически по умолчанию.
if mods["nanobots-refined-reforged"] then
    set_settings_default_value("bool-setting", "nanobots-auto", true)
    -- Звуки «Всё готово» и «Закончились материалы» нано-пушки выключены по умолчанию.
    set_settings_default_value("bool-setting", "nanobots-mute-launcher", true)
end
--ритег
if mods["RITEG"] then
    set_settings_default_value("int-setting", "__RITEG__autodeconstruct-health-threshold", 15)
end
--биг монстры
if mods["Big-Monsters"] then
    -- 1.1: event-days=100, tree-events-chance=0, max=365. В 2.0 автор сменил дефолты (6 / 1.0) и срезал потолок до 20.
    -- maximum_value правим первым: иначе значение/дефолт 100 нелегальны при max=20.
    required_setting("int-setting", "bm-event-days").maximum_value = 365
    set_settings_default_value("int-setting", "bm-event-days", 100)
    set_settings_default_value("double-setting", "bm-tree-events-chance", 0)
    set_settings_default_value("double-setting", "bm-biterzilla-min_evo", 0.4)
    set_settings_default_value("int-setting", "bm-difficulty-level", 5)
    set_settings_default_value("int-setting", "bm-invasion-chance", 0)
    set_settings_default_value("double-setting", "bm-invasion-min_evo", 0.4)
    set_settings_default_value("double-setting", "bm-soldiers-min_evo", 0.3)
    set_settings_default_value("bool-setting", "bm-spawn_near_nests", true)
    set_settings_default_value("int-setting", "bm-spidertron-chance", 20)
    set_settings_default_value("int-setting", "bm-swarm-chance", 20)
    set_settings_default_value("int-setting", "bm-volcano-chance", 0)
    set_settings_default_value("double-setting", "bm-volcano-max_evo", 1)
    set_settings_default_value("int-setting", "bm-worms-chance", 0)
end

-- DeleteChuncks
if mods["DeleteEmptyChunks"] then
    set_settings_default_value("int-setting", "DeleteEmptyChunks_radius", 1)
end
--even-distribution
if mods["even-distribution"] then
    set_settings_default_value("int-setting", "global-max-inventory-cleanup-range", 100)
end
if mods["paranoidal-deep-storage"] then
    set_settings_default_value("string-setting", "memory-unit-power-usage", "480kW")
end
if mods["ModuleInserterEx"] then
    set_settings_default_value("int-setting", "module-inserter-ex-proxies-per-tick", 10)
end
if mods["NightBrightness"] then
    set_settings_default_value("int-setting", "night_brightness_period_days", 24)
end
if mods["Noxys_Trees"] then
    set_settings_default_value("int-setting", "Noxys_Trees-maximum-trees-per-chunk", 256)
    set_settings_default_value("int-setting", "Noxys_Trees-ticks-between-operations", 61)
end
if mods["Picks-Inserter"] then
    set_settings_default_value("int-setting", "PI_clear_max", 1)
    set_settings_default_value("bool-setting", "PI_target_selection", false)
    set_settings_default_value("bool-setting", "PI_target_train_stop", false)
    set_settings_default_value("bool-setting", "PI_temp_unlock", false)
end
if mods["QualityOfLife"] then
    set_settings_default_value("double-setting", "qol-logistic-slots-flat-bonus", 0)
    set_settings_default_value("double-setting", "qol-logistic-slots-multiplier", 1)
    set_settings_default_value("double-setting", "qol-toolbelts-flat-bonus", 0)
    set_settings_default_value("double-setting", "qol-toolbelts-multiplier", 1)
end
if mods["Paranoidal-Rampant"] then
    set_settings_default_value("int-setting", "rampantFixed--attackWaveMaxSize", 55)
    set_settings_default_value("int-setting", "rampantFixed--maxNumberOfBuilders", 25)
    set_settings_default_value("int-setting", "rampantFixed--maxNumberOfSquads", 20)
    set_settings_default_value("bool-setting", "rampantFixed--undergroundAttack", false)

    set_settings_default_value("bool-setting", "rampantFixed--showPlanetAISettings", false)
    -- Безопасность: главный переключатель и ж/д включены, большие опоры ЛЭП тира 3–4 неуязвимы, лампы — нет.
    set_settings_default_value("bool-setting", "rampantFixed--safeBuildings", true)
    set_settings_default_value("string-setting", "rampantFixed--safeBuildings-bigElectricPoles", "tier-3-4")
    set_settings_default_value("bool-setting", "rampantFixed--safeBuildings-lamps", false)
    set_settings_default_value("bool-setting", "rampantFixed--safeBuildings-straightRail", true)
end
if mods["RSO-reforged"] then
    set_settings_default_value("double-setting", "rso-infinite-ore-threshold", 0.99)
    set_settings_default_value("bool-setting", "rso-remove-trees", true)
    set_settings_default_value("bool-setting", "rso-use-donuts", true)
    -- Месторождения на 50% шире (вместе с newbie_resourse: богатство x5).
    set_settings_default_value("double-setting", "rso-global-size-mult", 1.5)
end
-- end runtime.global
-- runtime.per_user влияют на каждого игрока в отдельности
if mods["Fill4Me"] then
    -- Защищаем здания, оружие и материалы от автоматической загрузки в топку.
    local fuel_blacklist = {
        "bi-dart-turret",
        "bi-dart-rifle",
        "bi-wood-pipe",
        "bi-wood-pipe-to-ground",
        "bi-wooden-chest-giga",
        "bi-wooden-chest-huge",
        "bi-wooden-chest-large",
        "bi-wooden-fence",
        "bi-wooden-pole-big",
        "bi-wooden-pole-huge",
        "small-electric-pole",
        "wooden-chest",
        "bi-seed",
        "seedling",
        "angels-solid-rubber",
        "bob-alien-artifact",
        "bob-alien-artifact-blue",
        "bob-alien-artifact-green",
        "bob-alien-artifact-orange",
        "bob-alien-artifact-purple",
        "bob-alien-artifact-red",
        "bob-alien-artifact-yellow",
        "bob-small-alien-artifact",
        "bob-small-alien-artifact-blue",
        "bob-small-alien-artifact-green",
        "bob-small-alien-artifact-orange",
        "bob-small-alien-artifact-purple",
        "bob-small-alien-artifact-red",
        "bob-small-alien-artifact-yellow",
        "angels-gas-butane-barrel",
        "angels-gas-ethane-barrel",
        "angels-gas-ethanol-barrel",
        "angels-gas-ethylene-barrel",
        "angels-gas-hydrazine-barrel",
        "angels-gas-hydrogen-barrel",
        "angels-gas-methane-barrel",
        "angels-gas-methanol-barrel",
        "angels-gas-propene-barrel",
        "angels-liquid-fuel-oil-barrel",
        "angels-liquid-naphtha-barrel",
        "bob-alien-fire-barrel",
        "bob-hydrazine-barrel",
        "bob-hydrogen-barrel",
        "bob-liquid-fuel-barrel",
        "crude-oil-barrel",
        "diesel-fuel-barrel",
        "heavy-oil-barrel",
        "light-oil-barrel",
        "petroleum-gas-barrel",
    }
    set_settings_default_value("string-setting", "fill4me-blacklist-fuel", table.concat(fuel_blacklist, ","))
end
if mods["paranoidal-CodexRPG"] then
    set_settings_default_value("bool-setting", "charxpmod_print_xp_user", true)
    set_settings_default_value("bool-setting", "charxpmod_hide_xp_panel", true)
end
if mods["PipeVisualizer-Updated-reforged"] then
    set_settings_default_value("double-setting", "pv-overlay-opacity", 0.6)
end
if mods["reskins-library"] then
    set_settings_default_value("bool-setting", "reskins-lib-display-notifications", false)
end
-- end runtime.per_user
-- startup влияют на прототипы(сущности, предметы, рецепты, технологии и их связи между собой)
-- From zzzcompability: keep Bob's alternative early progression disabled.
-- Preserve all three fields; default_value alone does not override a saved value.
do
    local setting = data.raw["bool-setting"]["bobmods-burnerphase"]
    if setting then
        setting.hidden = true
        setting.forced_value = false
        setting.default_value = false
    end
end
if mods["aai-industry"] then
    set_settings_default_value("int-setting", "aai-burner-turbine-efficiency", 25)

    local fuel_processor = data.raw["bool-setting"]["aai-fuel-processor"]
    if fuel_processor then
        fuel_processor.default_value = false
        fuel_processor.hidden = true
        fuel_processor.forced_value = false
    end
end
if mods["Aircraft-space-age-reforged"] then
    set_settings_default_value("bool-setting", "aircraft-hardmode", true)
    set_settings_default_value("bool-setting", "inserter-immunity", true)
end
if mods["angelsrefining"] then
    set_settings_default_value("bool-setting",   "angels-enable-hide-void", true)
end
if mods["angelsinfiniteores"] then
    set_settings_default_value("bool-setting", "angels-enablefluidreq", true)
    set_settings_default_value("int-setting", "angels-infinite-yield", 1)
end
if mods["BatteryElectricTrain"] then
    set_settings_default_value("bool-setting", "bet-cheatsy-wagons", true)
end
if mods["BottleneckLite"] then
    set_settings_default_value("bool-setting", "bnl-include-mining-drills", false)
end
if mods["bobassembly"] then
    -- Petrochem has already chosen the centrifuges and the providers of
    -- chemical plants and electrolysers. Do not advertise contrary defaults
    -- for a hidden, forced switch. Keep the standalone defaults otherwise.
    local function assembly_default(suffix, value)
        local id = "bobmods-assembly-" .. suffix
        local setting = data.raw["bool-setting"][id]
        if setting and setting.hidden and setting.forced_value ~= nil then value = setting.forced_value end
        set_settings_default_value("bool-setting", id, value)
    end
    assembly_default("centrifuge", false)
    set_settings_default_value("bool-setting", "bobmods-assembly-oilfurnaces", false)
    assembly_default("chemicalplants", true)
    set_settings_default_value("bool-setting", "bobmods-assembly-distilleries", false)
    assembly_default("electrolysers", true)
    set_settings_default_value("bool-setting", "bobmods-assembly-limits", false)
    set_settings_default_value("bool-setting", "bobmods-assembly-multipurposefurnaces", true)
end
if mods["bobenemies"] then
    set_settings_default_value("bool-setting", "bobmods-enemies-superspawner", true)
end
if mods["bobores"] then
    set_settings_default_value("double-setting", "bobmods-gems-amethystratio", 0.2)
    set_settings_default_value("double-setting", "bobmods-gems-diamondratio", 0.1)
    set_settings_default_value("double-setting", "bobmods-gems-emeraldratio", 0.3)
    set_settings_default_value("double-setting", "bobmods-gems-rubyratio", 0.5)
    set_settings_default_value("double-setting", "bobmods-gems-sapphireratio", 0.4)
    set_settings_default_value("double-setting", "bobmods-gems-topazratio", 0.15)
end
if mods["boblogistics"] then
    -- Preserve the existing inserter recipe chain when Refining's Industries guard is off.
    if not mods["angelsindustries"] then
        angelsmods.settings.hide_setting("bool-setting", "bobmods-logistics-inserterrequireprevious")
    end
    set_settings_default_value("int-setting", "bobmods-logistics-fluidwagonbase", 25)
    set_settings_default_value("bool-setting", "bobmods-logistics-beltoverhaulspeed", true)
    set_settings_default_value("int-setting", "bobmods-logistics-beltperlevel", 6)
    set_settings_default_value("double-setting", "bobmods-logistics-beltspeedperlevel", 12.5)
    set_settings_default_value("int-setting", "bobmods-logistics-beltstarting", 4)
    set_settings_default_value("bool-setting", "bobmods-logistics-ugdistanceoverhaul", false)
end
if mods["bobmining"] then
    set_settings_default_value("bool-setting", "bobmods-mining-steamminingdrills", false)
    set_settings_default_value("bool-setting", "bobmods-mining-waterminers", false)
end
if mods["bobmodules"] then
    set_settings_default_value("bool-setting", "bobmods-modules-enablegodmodules", true)

    -- Beta 8 defaults; Bob 2.1 raised these five lower bounds to 0.01.
    for _, name in ipairs({
        "bobmods-modules-start-bonus-speed",
        "bobmods-modules-start-bonus-productivity",
        "bobmods-modules-start-bonus-consumption",
        "bobmods-modules-start-bonus-pollution",
        "bobmods-modules-start-bonus-pollutioncreate",
    }) do
        local setting = data.raw["double-setting"] and data.raw["double-setting"][name]
        if not setting then
            error("Настройка мода data.raw['double-setting']['" .. name .. "'] не существует!")
        end
        setting.minimum_value = 0
        set_settings_default_value("double-setting", name, 0)
    end

    set_settings_default_value("double-setting", "bobmods-modules-perlevel-bonus-speed", 0.20)
    set_settings_default_value("double-setting", "bobmods-modules-perlevel-bonus-productivity", 0.05)
    set_settings_default_value("double-setting", "bobmods-modules-perlevel-bonus-pollution", 0.15)
    set_settings_default_value("double-setting", "bobmods-modules-perlevel-penalty-pollution", 0.15)
    set_settings_default_value("double-setting", "bobmods-modules-start-penalty-speed", 0.20)
    set_settings_default_value("double-setting", "bobmods-modules-start-penalty-consumption", 0)
    set_settings_default_value("double-setting", "bobmods-modules-start-penalty-pollution", 0)
end
if mods["bobplates"] then
    set_settings_default_value("bool-setting", "bobmods-plates-bluedeuterium", true)
    -- Keep the palette previously selected by Reskins Angels for the same pack setup.
    if mods["reskins-angels"] and not mods["angelsindustries"] then
        angelsmods.settings.hide_setting("bool-setting", "bobmods-plates-bluedeuterium", true)
    end
    set_settings_default_value("bool-setting", "bobmods-plates-cheapersteel", false)
    set_settings_default_value("int-setting", "bobmods-plates-inventorysize", 60)
end
if mods["bobpower"] then
    set_settings_default_value("bool-setting", "bobmods-power-burnergenerator", false)
    set_settings_default_value("bool-setting", "bobmods-power-fluidgenerator", false)
    set_settings_default_value("bool-setting", "bobmods-power-heatsources", false)
end

if mods["bobrevamp"] then
    set_settings_default_value("bool-setting", "bobmods-revamp-oil", false)
end
if mods["ElectricResistance2"] then
    set_settings_default_value("int-setting", "electric-resistance-power-consumption", 2)
end
if mods["HeroTurretRedux"] then
    set_settings_default_value(
        "string-setting",
        "heroturrets-csv-names",
        "Ефрейтор,Капрал,Сержант,Старшина,Лейтенант,Капитан,Майор,Подполковник,Полковник,Генерал,Генералиссимус,Легендарный"
    )
    set_settings_default_value("int-setting", "heroturrets-setting-artillery-turret-kill-multiplier", 20)
    set_settings_default_value("int-setting", "heroturrets-setting-electric-turret-kill-multiplier", 20)
    set_settings_default_value("int-setting", "heroturrets-setting-level-buff-modifier", 100)
    set_settings_default_value("int-setting", "heroturrets-setting-level-up-modifier", 100)
    set_settings_default_value("bool-setting", "heroturrets-use-csv", true)
end
if mods["minime"] then
    set_settings_default_value("bool-setting", "minime_character-selector", false)
end
if mods["Noxys_Trees"] then
    set_settings_default_value("double-setting", "Noxys_Trees-emission_multiplier", 1.5)
end
if mods["P-U-M-P-S"] then
    set_settings_default_value("bool-setting", "osm-pumps-burner-offshore-pump", true)
end
if mods["Paranoidal-Rampant"] then
    set_settings_default_value("bool-setting", "rampantFixed--allowLongRangeImmunity", false)
    set_settings_default_value("bool-setting", "rampantFixed--allowOneshotProtection", false)
    set_settings_default_value("bool-setting", "rampantFixed--removeBloodParticles", true)
    set_settings_default_value("int-setting", "rampantFixed--tierEnd", 10)
    set_settings_default_value("int-setting", "rampantFixed--unitAndSpawnerFadeTime", 20)
end
if mods["research_evolution_factor"] then
    set_settings_default_value("bool-setting", "research-evolution-factor-ignore-inf", true)
    set_settings_default_value("bool-setting", "research-evolution-factor-ignore-qol", true)
end
if mods["reskins-angels"] then
    set_settings_default_value("bool-setting", "reskins-angels-use-angels-material-colors-pipes", false)
    set_settings_default_value("bool-setting", "reskins-angels-use-vanilla-chemical-plant-sprites", true)
end
if mods["reskins-bobs"] then
    set_settings_default_value("bool-setting", "reskins-bobs-flip-bulk-inserter-icons", true)
end
if mods["reskins-library"] then
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-0", "402000")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-1", "de9400")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-2", "c20600")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-3", "1b87c2")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-4", "a600bf")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-5", "23de55")
    -- set_settings_default_value("string-setting", "reskins-lib-custom-colors-tier-6", "4d4cff")
    -- Beta 8: цвет по номеру машины, а не по месту в технологической цепочке.
    set_settings_default_value("string-setting", "reskins-lib-tier-mapping", "traditional-map")
end
if mods["Rocket-Silo-Construction"] then
    set_settings_default_value("bool-setting", "rsc-st-not-removable-silo", true)
    set_settings_default_value("bool-setting", "rsc-st-not-removable-site", true)
end
if mods["Warehousing"] then
    set_settings_default_value("bool-setting", "Warehousing-sixteen-mode", true)
end
if mods["WideChests"] then
    set_settings_default_value("int-setting", "WideChests_inventory-size-limit", 350)
    set_settings_default_value("double-setting", "WideChests_inventory-size-multiplier", 0.3)
    set_settings_default_value("int-setting", "WideChests_max-chest-height", 6)
    set_settings_default_value("int-setting", "WideChests_max-chest-width", 6)
end

if mods["UnrealisticReactors"] then
    if mods["bobpower"] then
        set_settings_default_value("bool-setting", "realistic-reactors-disable-vanilla-reactor", false)
    end
end
if mods["scattergun_turret"] then
    -- prepare_range всех турелей W93 задаёт zzz (turret-stats-1_1), переключатель ни на что не влиял.
    local pretargeting = data.raw["bool-setting"]["enable-pretargeting"]
    if pretargeting then
        pretargeting.hidden = true
        pretargeting.forced_value = true
    end
end
-- HeroTurretRedux: всегда скрыт, как heroturrets в Beta 8 (перенесено из zzzparanoidal-settings 0.3.0).
-- forced — значение, от которого зависит сборка; иначе остаётся значение из mod-settings.dat.
if mods["HeroTurretRedux"] then
	local function hide_hero_setting(setting_type, name, forced)
		local setting = data.raw[setting_type] and data.raw[setting_type][name]
		if not setting then
			log("zzzparanoidal: setting not found: " .. name)
			return
		end
		setting.hidden = true
		if forced == nil then return end
		if setting_type == "bool-setting" then
			setting.forced_value = forced
		else
			setting.default_value = forced
			setting.allowed_values = { forced }
		end
	end
	-- Ранговые предметы видны в своей вкладке «Турели-герои», как в Beta 8.
	hide_hero_setting("bool-setting", "heroturrets-hide-ranked-from-ghost-cursor", false)
	-- Ранги строятся в data-final-fixes, после финальных характеристик турелей из zzzparanoidal.
	hide_hero_setting("string-setting", "heroturrets-setting-run-in-updates", "False")
	for _, name in ipairs({
		"heroturrets-setting-level-up-modifier", "heroturrets-setting-level-buff-modifier",
		"heroturrets-setting-ammo-turret-kill-multiplier", "heroturrets-setting-fluid-turret-kill-multiplier",
		"heroturrets-setting-electric-turret-kill-multiplier", "heroturrets-setting-artillery-turret-kill-multiplier",
	}) do hide_hero_setting("int-setting", name) end
	for _, name in ipairs({
		"heroturrets-allow-ghost-rank", "heroturrets-allow-artillery-turrets", "heroturrets-allow-blueprint-rank",
		"heroturrets-use-csv", "heroturrets-use-csv-kills", "heroturrets-use-csv-damage", "heroturrets-use-csv-buff",
		"heroturrets-use-csv-health-buff", "heroturrets-use-csv-range-buff", "heroturrets-use-csv-firerate-buff",
		"heroturrets-use-csv-attack-speed-buff", "heroturrets-use-csv-turret-rotation-buff",
		"heroturrets-max-health-on-rank", "heroturrets-update-ammo-ranges",
	}) do hide_hero_setting("bool-setting", name) end
	for _, name in ipairs({
		"heroturrets-kill-counter", "heroturrets-damage-counter", "heroturrets-allow-damage", "heroturrets-csv-names",
		"heroturrets-csv-kill", "heroturrets-csv-damage", "heroturrets-csv-buff", "heroturrets-csv-health-buff",
		"heroturrets-csv-range-buff", "heroturrets-csv-firerate-buff", "heroturrets-csv-attack-speed-buff",
		"heroturrets-csv-turret-rotation-buff",
	}) do hide_hero_setting("string-setting", name) end
end
-- These Bob and Bio Industries families supply required recipes, crane bases and power infrastructure.
-- Keep the settings readable by their owners. Hiding alone does not override a saved value.
local required_startup = {
    ["bobmods-assembly-electronicmachines"] = true,
    ["bobmods-assembly-furnaces"] = true,
    ["bobmods-enemies-enableartifacts"] = true,
    ["bobmods-logistics-beltoverhaul"] = true,
    ["bobmods-logistics-disableroboports"] = false, -- keep full roboports
    ["bobmods-logistics-inserteroverhaul"] = true,
    ["bobmods-logistics-trains"] = true,
    ["bobmods-mining-miningdrills"] = true,
    ["bobmods-power-accumulators"] = true,
    ["bobmods-power-poles"] = true,
    ["bobmods-power-solar"] = true,
    ["bobmods-power-steam"] = true,
}
if mods["Bio_Industries_2"] then
    required_startup.BI_Bio_Fuel = true
    required_startup.BI_Solar_Additions = true
end
for name, value in pairs(required_startup) do
    local setting = data.raw["bool-setting"][name]
    assert(setting and setting.setting_type == "startup", "Missing required Paranoidal startup setting: " .. name)
    setting.default_value = value
    setting.forced_value = value
    setting.hidden = true
end
-- end startup
require("tweaks.custom.locale-settings")

-- Describe the pack's final writers for the settings that remain in the menu.
local function pack_setting(kind, id, key)
    local setting = (data.raw[kind] or {})[id]
    if setting then setting.localised_description = {"mod-setting-description.paranoidal-pack-" .. key} end
    return setting
end
pack_setting("bool-setting", "angels-enablefluidreq", "infinite-ore-fluid")
pack_setting("bool-setting", "bobmods-logistics-beltoverhaulspeed", "belt-speed")
pack_setting("double-setting", "bobmods-logistics-beltspeedperlevel", "belt-speed")
for _, stage in ipairs({"start", "perlevel"}) do
    for _, effect in ipairs({"speed", "productivity"}) do
        pack_setting("double-setting", "bobmods-modules-" .. stage .. "-bonus-" .. effect, "module-" .. effect)
    end
end
local legacy_god = pack_setting("bool-setting", "bobmods-modules-enablegodmodules", "legacy-god")
if legacy_god then legacy_god.localised_name = {"mod-setting-name.paranoidal-pack-legacy-god"} end
