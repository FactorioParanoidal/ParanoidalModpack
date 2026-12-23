--[=[

    File containing the primary logic for the mod.

    Since v2.0.0 no more state is stored in the
    global table, and instead all information can
    be derived from the researched technologies.

]=]

local categories = require('categories')
local paranoidal_debug = require('paranoidal-debug-chat')
local config = require('config_control')
local technology_formats = require('defines.technology_name_formats')
local setting_formats = require('defines.setting_name_formats')

local is_logging_enabled = false

local function plog(str, ...)
    if is_logging_enabled then
        log(('[qol] ' .. str):format(...))
    end
end

local function setting_is_research_enabled(category_name)
    return settings.startup[setting_formats.research_enabled:format(category_name)].value
end
local function setting_multiplier(category_name)
    return settings.global[setting_formats.multiplier:format(category_name)].value
end
local function setting_flat_bonus(category_name)
    return settings.global[setting_formats.flat_bonus:format(category_name)].value
end
local function setting_effect_enabled(category_name, effect_toggle)
    return settings.global[setting_formats.effect_flag:format(category_name, effect_toggle)].value
end

--[=[
    Calculates the total bonus at a particular set of levels.

    @param  category  Category
    @param  levels    number[]
        The amount of finished researches in each tier
]=]
local function calculate_technology_bonus_at(category, levels)
    local tiers = config[category.name]
    assert(#levels == #tiers, 'Размер массива уровней должен совпадать с количеством уровней категории')
    local multiplier = setting_multiplier(category.name)

    local bonus = 0
    for index, tier in ipairs(tiers) do
        bonus = bonus + tier.bonus_per_technology * levels[index]
    end
    bonus = bonus * multiplier

    if category.type == 'double' then
        return bonus
    else
        return math.ceil(bonus)
    end
end

--[=[
    Determines how many technologies have been researched in a specific category
    and tier.
    @param  force          LuaForce
    @param  category       Category
    @param  tier_index     number
    @return number  Index of the technology within the tier that has
                    **finished** being researched.
--]=]
local function get_researched_count_within_tier(force, category, tier_index)
    local technologies = force.technologies
    local technology_count = config[category.name][tier_index].technology_count
    -- If infinite research
    if technology_count == 0 then
        local tech = technologies[technology_formats.player:format(category.name, tier_index, 1)]
        return tech and math.max(0, tech.level - 1) or 0
    end
    for i = technology_count, 1, -1 do
        local tech = technologies[technology_formats.player:format(category.name, tier_index, i)]
        if tech and tech.researched then
            return i
        end
    end
    return 0
end

--[=[
    Runs get_researched_count_within_tier for each tier.
    @param  force          LuaForce
    @param  category       Category
    @return number[]
]=]
local function get_tier_research_levels(force, category)
    local levels = {}
    for tier_index = 1, #config[category.name] do
        levels[tier_index] = get_researched_count_within_tier(force, category, tier_index)
    end
    return levels
end

--[=[
    Updates the field values for a specific force and category.
    @param  force          LuaForce
    @param  category       Category
]=]
local function update_for_force_and_category(force, category)
    local bonus = setting_flat_bonus(category.name)
    if setting_is_research_enabled(category.name) then
        local levels = get_tier_research_levels(force, category)
        bonus = bonus + calculate_technology_bonus_at(category, levels)
    end

    if bonus < 0 then
        plog('detected negative bonus for %q of value %s, clamping', category.name, bonus)
        bonus = 0
    end

    local internal_technology_count = category.internal_technology_spec.count
    local internal_value_scale = category.internal_technology_spec.value_scale
    local requested_units = math.ceil(bonus / internal_value_scale - 0.01)
    local maximum_units = math.pow(2, internal_technology_count) - 1
    -- Keep the saved input and earned levels. Only the effective QoL contribution
    -- is bounded by the effect ladder already generated for this category.
    if requested_units > maximum_units then
        log({'qol-effect-limits.saturated', force.name, category.name,
            ('%.12g'):format(bonus), ('%.12g'):format(maximum_units * internal_value_scale)})
    end
    local effective_units = math.min(requested_units, maximum_units)
    for _, effect in ipairs(category.effects) do
        local remainder = effective_units
        if category.effect_settings and
            category.effect_settings[effect] and
            not setting_effect_enabled(category.name, category.effect_settings[effect])
        then
            remainder = 0
        end
        local pending_disables = {}
        for n = internal_technology_count - 1, 0, -1 do
            local value = math.pow(2, n)
            local tech = force.technologies[technology_formats.internal:format(effect, n + 1)]

            if remainder >= value then
                remainder = remainder - value
                if not tech.researched then
                    plog(' enabled internal tech: %q (%d * %f) for force %q', tech.name, value, internal_value_scale, force.name)
                    tech.researched = true
                end
            elseif tech.researched then
                plog('disabled internal tech: %q (%d * %f) for force %q', tech.name, value, internal_value_scale, force.name)
                pending_disables[#pending_disables + 1] = tech
            end
        end

        for _, tech in ipairs(pending_disables) do
            tech.researched = false
            tech.enabled = false
        end
    end
end

--[=[
    Updates the field values for a specific force.
    @param  force          LuaForce
]=]
local function update_for_force(force)
    for _, category in ipairs(categories.list) do
        update_for_force_and_category(force, category)
    end
end

--[=[
    Updates the field values for a all forces.
]=]
local function update_for_all_forces()
    for _, force in pairs(game.forces) do
        update_for_force(force)
    end
end

--[=[
    Parses the name of a technology
    @param  research_name  string
    @return nothing or
            category          Category
            tier_index        number
            technology_index  number
]=]
local function parse_research_name(research_name)
    local category_name, tier_index, technology_index = research_name:match('^qol%-([a-z-]-)%-(%d+)%-(%d+)$')
    if not category_name then return end

    local tiers = config[category_name]
    local category = categories.map[category_name]
    tier_index, technology_index = tonumber(tier_index), tonumber(technology_index)
    local tier = tiers and tiers[tier_index]
    -- An infinite tier is emitted once at ordinal 1; its live level is read separately.
    if not category or not tier or technology_index < 1 or technology_index > math.max(1, tier.technology_count) then
        game.print(('[qol] предупреждение: неизвестная технология, ошибка или конфликт с другим модом? %q'):format(research_name))
        return
    end

    return category, tier_index, technology_index
end

-- Visible research is authoritative. The qolinternal-* bits we write below
-- are not player research and must not trigger another update.
local function research_changed(event)
    local research = event.research
    if not (research and research.valid) then return end
    local category = parse_research_name(research.name)
    if not category then return end
    plog('research changed %q', research.name)
    update_for_force_and_category(research.force, category)
end
script.on_event({defines.events.on_research_finished, defines.events.on_research_reversed}, research_changed)

-- A union of two binary ladders is not the encoding of the merged bonus.
-- New and reset forces also need the configured flat contribution.
script.on_event({defines.events.on_force_created, defines.events.on_force_reset}, function(event)
    if event.force.valid then update_for_force(event.force) end
end)
script.on_event(defines.events.on_forces_merged, function(event)
    if event.destination.valid then update_for_force(event.destination) end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function (event)
    if not event.setting or event.setting:find('qol-', 1, true) ~= 1 then
        return
    end

    log('setting changed')
    update_for_all_forces()
end)
script.on_init(function ()
    update_for_all_forces()
end)

script.on_configuration_changed(function (changes)
    local was_logging_enabled = is_logging_enabled
    is_logging_enabled = true

    plog('configuration change detected, updating for all forces and resetting technology effects')
    update_for_all_forces()

    is_logging_enabled = was_logging_enabled

    local qol_research = changes.mod_changes and changes.mod_changes.qol_research
    if qol_research ~= nil then
        local old_version = qol_research.old_version
        if old_version ~= nil then
            local version_major = tonumber(old_version:match('^(%d+)%.%d+%.%d+$'))
            if version_major and version_major < 3 then
                paranoidal_debug.print('[qol] Выполнено обновление до версии 3')
                paranoidal_debug.print('[qol] Редактор конфигурации: https://qol-research.aidiakapi.com/')
            end
        end
    end
end)

local function command_player(event)
    if event.player_index then return game.get_player(event.player_index) end
    local message = '/' .. event.name .. ': команду должен выполнить игрок-администратор.'
    localised_print(message)
    rcon.print(message)
end

commands.add_command('qol-sync', [[Синхронизирует все эффекты технологий. Можно запустить вручную после отмены исследования технологии с помощью команд или модов.]], function (event)
    local player = command_player(event)
    if not player then return end
    if player.admin then
        local was_logging_enabled = is_logging_enabled
        is_logging_enabled = true
        update_for_all_forces()
        plog('syncing completed')
        is_logging_enabled = was_logging_enabled
        player.print('[qol] Синхронизация завершена; подробности см. в журнале.')
    else
        player.print('[qol] Для выполнения этой команды нужны права администратора.')
    end
end)

commands.add_command('qol-reset-technology-effects', [[Вызывает LuaForce::reset_technology_effects() для всех сил.]], function (event)
    local player = command_player(event)
    if not player then return end
    if player.admin then
        for _, force in pairs(game.forces) do
            force.reset_technology_effects()
        end
        player.print('[qol] Эффекты технологий сброшены.')
    else
        player.print('[qol] Для выполнения этой команды нужны права администратора.')
    end
end)
