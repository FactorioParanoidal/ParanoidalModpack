require('prototypes.scripts.util')
heroturrets.util = get_utils()
local utils = heroturrets.util
local excluded = require('compatibility').turret_name_is_excluded
local badges = require('prototypes.scripts.badges')
local weapons = require('prototypes.scripts.rank-weapons')
local names = utils.get_rank_names()
local bonuses = require('prototypes.scripts.rank-bonuses')(#names)
local startup = settings.startup
local mode = startup['heroturrets-kill-counter'].value
local hide_rank = startup['heroturrets-hide-ranked-from-ghost-cursor'].value
local artillery_enabled = startup['heroturrets-allow-artillery-turrets'].value
local types = {'ammo-turret', 'fluid-turret', 'electric-turret', 'artillery-turret'}
local skip = {['chcs-solar-laser-tower']=true, ['zeus-wrath-zeus-turret']=true}

data:extend({
    {type='item-group', name='hero_group', order='z', icon_size=128,
        icon=mods.bobwarfare and '__bobwarfare__/graphics/icons/technology/plasma-turrets.png'
            or '__HeroTurretRedux__/graphics/technology/hero-tech-1.png'},
    {type='item-subgroup', name='hero_subgroup', group='hero_group', order='e'},
})

-- Only a single deterministic turret drop can carry the individual rank.
-- Keep the result structure intact, including statistics and quality fields.
local function mined_item(mine)
    if not mine then return end
    if not mine.results then
        if (mine.count or 1) == 1 then return mine.result end
        return
    end
    local p = mine.results[1]
    if not p or mine.results[2] or (p.type or 'item') ~= 'item' then return end
    if (p.probability or 1) ~= 1 or (p.independent_probability or 1) ~= 1 or (p.extra_count_fraction or 0) ~= 0 then return end
    if p.amount == 1 or p.amount_min == 1 and p.amount_max == 1 then return p.name end
end
local function set_drop(entity, name)
    local mine = entity.minable
    if mine.results then mine.results[1].name = name else mine.result = name end
end
-- Only index the families, not their contents. Rank generation adds items
-- during this pass; later probes must see those writes and new buckets.
local item_types = {}
for kind in pairs(defines.prototypes.item) do item_types[#item_types+1] = kind end
local function find_item(name)
    for i = 1, #item_types do
        local group = data.raw[item_types[i]]
        if group and group[name] then return group[name] end
    end
end

local function recycling_recipe(recipe)
    if recipe.category == 'recycling' then return true end
    if recipe.categories then
        for _,kind in ipairs(recipe.categories) do
            if kind == 'recycling' then return true end
        end
    end
    return false
end

local function candidates()
    local list, unnamed = {}, {}
    -- Snapshot before extending data.raw so that no rank becomes a new base.
    for _,kind in ipairs(types) do
        for name,entity in pairs(data.raw[kind] or {}) do
            local drop = mined_item(entity.minable)
            if drop and not skip[drop] and not excluded(name) and entity.subgroup ~= 'enemies'
                and (entity.max_health or 0) > 1 and badges.supported(entity) then
                local item = find_item(drop)
                if item and item.place_result and not item.hidden and
                    (item.place_result == name or drop == 'obelisk-of-light' and item.place_result == drop) then
                    local entry = {item=item, entity=entity, recipe=data.raw.recipe[name] or data.raw.recipe[drop]}
                    list[#list+1] = entry
                    if not entry.recipe then unnamed[drop] = entry end
                end
            end
        end
    end
    -- Some mods name the recipe after the process instead of its output. Never
    -- use a self-recycling recipe as evidence that the turret is craftable.
    if next(unnamed) then
        for _,recipe in pairs(data.raw.recipe) do
            if recipe.results and not recycling_recipe(recipe) then
                for _,p in ipairs(recipe.results) do
                    local entry = unnamed[p.name]
                    if entry and (p.type or 'item') == 'item' then
                        entry.recipe, unnamed[p.name] = recipe, nil
                    end
                end
                if not next(unnamed) then break end
            end
        end
    end
    return list
end

-- Index each existing effect once, before inserting hidden rank effects. In
-- particular, the cost no longer grows with the number of already made ranks.
local bonuses_by_base = {}
for _,technology in pairs(data.raw.technology) do
    local effects = technology.effects
    if effects then
        local source
        for _,effect in ipairs(effects) do
            if effect.type == 'turret-attack' and effect.turret_id then
                if not source then
                    source = {effects=effects, by_id={}, flammable=technology.name:find('^refined%-flammables%-') ~= nil}
                end
                local id = effect.turret_id
                if not source.by_id[id] then
                    local list = bonuses_by_base[id] or {}
                    list[#list+1] = source
                    bonuses_by_base[id] = list
                end
                source.by_id[id] = effect
            end
        end
    end
end
local function inherit_research(base, entity, rank)
    local sources = bonuses_by_base[base.name]
    if not sources then return end
    for _,src in ipairs(sources) do
        local scale
        if base.type == 'ammo-turret' then scale = 1
        elseif base.type == 'fluid-turret' and src.flammable then scale = 1 + 0.25 * rank end
        if scale and not src.by_id[entity.name] then
            local effect = table.deepcopy(src.by_id[base.name])
            effect.turret_id, effect.hidden, effect.modifier = entity.name, true, effect.modifier * scale
            src.effects[#src.effects+1] = effect
            src.by_id[entity.name] = effect
        end
    end
end

local created = {}
local function register_item(item)
    data:extend({item})
    if not item.hidden then created[#created+1] = item end
end
local function tagged(item, base)
    local tag = table.deepcopy(item)
    tag.type, tag.name = 'item-with-tags', item.name .. '-with-tags'
    tag.localised_name = tag.localised_name or base.localised_name or {'entity-name.' .. base.name}
    tag.hidden_in_factoriopedia = true
    tag.order = (item.order or '') .. '.tag'
    register_item(tag)
    return tag.name
end
local function adjust(entity, factor)
    local hp = math.floor(entity.max_health * factor.health / 10) * 10
    if hp > 0 then entity.max_health = hp end
    if entity.rotation_speed then entity.rotation_speed = entity.rotation_speed * factor['turret-rotation'] end
    if entity.turret_rotation_speed then entity.turret_rotation_speed = entity.turret_rotation_speed * factor['turret-rotation'] end
    if entity.preparing_speed then entity.preparing_speed = entity.preparing_speed * factor['attack-speed'] end
    if entity.attacking_speed then entity.attacking_speed = entity.attacking_speed * factor['attack-speed'] end
    if entity.prepare_range then entity.prepare_range = entity.prepare_range * factor.range end
    if entity.manual_range_modifier then entity.manual_range_modifier = entity.manual_range_modifier * factor.range end
    if entity.turn_after_shooting_cooldown then
        entity.turn_after_shooting_cooldown = math.min(180, math.max(10, entity.turn_after_shooting_cooldown / factor.firerate))
    end
end
-- Only the strings are shared. Captions, icons, weapons and drops still
-- belong to their own base/rank combination.
local labels = {}
for i,title in ipairs(names) do
    labels[i] = {prefix='hero-turret-' .. i .. '-for-', suffix=' ' .. title, order=string.format('[%02d]', i)}
end
local function make_rank(base, item, rank, label, enabled)
    local prefix = label.prefix
    local name = prefix .. base.name
    local caption = utils.get_name_for(item, '', label.suffix, base)
    local product = {
        type='item', name=prefix .. item.name, localised_name=caption,
        localised_description=item.localised_description or base.localised_description,
        icons=badges.icons(item, rank), subgroup='hero_subgroup',
        order=(item.order or '[') .. item.name .. ']' .. label.order,
        place_result=enabled and (prefix .. item.place_result) or item.place_result,
        stack_size=item.stack_size, weight=item.weight, hidden_in_factoriopedia=true, hidden=hide_rank,
    }
    local relic = base.name == 'pd-relic-knuckle'
    if relic then
        -- Keep a stackable item per attained rank, without a recipe, recycling
        -- registration or per-stack kill tags. The first rank still needs a kill.
        product.subgroup, product.auto_recycle = item.subgroup, false
        product.localised_description = {'item-description.' .. item.name}
        data:extend({product})
    elseif not find_item(product.name) then register_item(product) end
    local drop = product.name
    if not relic and mode == 'Exact' then drop = tagged(product, base) end
    if not enabled or mode == 'Disable' then drop = item.name end

    local entity = table.deepcopy(base)
    entity.name, entity.next_upgrade = name, nil
    entity.localised_name, entity.localised_description = caption, base.localised_description or item.localised_description
    entity.hidden_in_factoriopedia = true
    -- Hide built-in ammunition in research tooltips, not turrets needed by Autofill.
    if entity.type == 'electric-turret' or entity.type == 'fluid-turret' then entity.hidden = true end
    set_drop(entity, drop)
    adjust(entity, bonuses[rank])
    if relic then
        -- Scaling this long-range turret must not rewrite all bullet deliveries.
        local attack = entity.attack_parameters
        attack.range = attack.range * bonuses[rank].range
        attack.cooldown = attack.cooldown / bonuses[rank].firerate
        entity.localised_description = product.localised_description
    else
        weapons.apply(entity, rank, bonuses[rank], item.name == 'railgun-turret')
    end
    badges.apply(entity, rank)
    data:extend({entity})
    -- In updates the relic's own technology effects may not yet exist.
    inherit_research(relic and data.raw['ammo-turret']['gun-turret'] or base, entity, rank)
end

for _,entry in ipairs(candidates()) do
    if entry.recipe then
        local base, item = entry.entity, entry.item
        local enabled = base.type ~= 'artillery-turret' or artillery_enabled
        if enabled and item.place_result == base.name then
            base.fast_replaceable_group = base.fast_replaceable_group or base.name
        end
        if mode == 'Exact' then
            base.minable = table.deepcopy(base.minable)
            set_drop(base, tagged(item, base))
        end
        for i,label in ipairs(labels) do make_rank(base, item, i, label, enabled) end
    end
end
-- The general exclusion remains in force for all other relics. This one is
-- earned intact in Titan; do not make a dummy recipe just to admit it.
local fist = data.raw['ammo-turret']['pd-relic-knuckle']
local reward = data.raw.item['pd-relic-knuckle']
if fist and reward and reward.place_result == fist.name and badges.supported(fist) then
    for i, label in ipairs(labels) do make_rank(fist, reward, i, label, true) end
end
weapons.finish()

-- The pack has already handled existing recipes. Apply the same unlock and
-- signal policy only to our late additions, without rescanning every recipe.
if mods.recycler then
    local recycling = require('__recycler__.recycling')
    local visible = startup['paranoidal-recipe-signals-visible']
    local added = {}
    for _,item in ipairs(created) do
        local key = item.name .. '-recycling'
        if not data.raw.recipe[key] then
            recycling.generate_self_recycling_recipe(item)
            local recipe = data.raw.recipe[key]
            if recipe then
                recipe.enabled = true
                if visible and not visible.value then recipe.hide_from_signal_gui = true end
                added[key] = true
            end
        end
    end
    local tech = data.raw.technology.recycling
    local effects = tech and tech.effects
    if effects and next(added) then
        local write = 1
        for _,effect in ipairs(effects) do
            if not (effect.type == 'unlock-recipe' and added[effect.recipe]) then
                effects[write] = effect
                write = write + 1
            end
        end
        for i = #effects, write, -1 do effects[i] = nil end
    end
end
