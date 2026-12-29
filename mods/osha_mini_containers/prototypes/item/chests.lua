local variants = require('prototypes.item.variants')
local subgroup = 'mini-containers'
data:extend({{type = 'item-subgroup', name = subgroup, group = 'logistics', order = 'a9[container-1]'}})

local function ingredient(name, amount) return {type = 'item', name = name, amount = amount} end
local function ingredients(logistic)
    if not logistic then return {ingredient('steel-plate', 2)} end
    return {ingredient('mini-steel-chest', 1), ingredient('electronic-circuit', 3), ingredient('advanced-circuit', 1)}
end

local function copy(kind, spec)
    local prototype = table.deepcopy(data.raw[kind][spec.base])
    prototype.name = spec.id
    -- Inherited layers take precedence over icon. Names and descriptions likewise
    -- belong to the mini prototype, not to the full-size chest it was copied from.
    prototype.icons, prototype.icon, prototype.icon_size = nil, spec.icon, 64
    prototype.icon_mipmaps = nil
    prototype.localised_name, prototype.localised_description = nil, nil
    return prototype
end

local function unlock(technology, name)
    if not technology then return false end
    local effects = technology.effects or {}
    for _, effect in pairs(effects) do
        if effect.type == 'unlock-recipe' and effect.recipe == name then return true end
    end
    effects[#effects + 1] = {type = 'unlock-recipe', recipe = name}
    technology.effects = effects
    return true
end

-- Build this index only for overhauls missing a standard unlock. This file
-- adds mini recipes, never the full-size unlocks used as keys here.
local donors
local function donor_technologies(base)
    if not donors then
        donors = {}
        for _, spec in ipairs(variants) do donors[spec.base] = {} end
        for _, tech in pairs(data.raw.technology) do
            if tech.effects then
                for _, effect in pairs(tech.effects) do
                    local list = effect.type == 'unlock-recipe' and donors[effect.recipe]
                    if list and list[#list] ~= tech then list[#list + 1] = tech end
                end
            end
        end
    end
    return donors[base]
end

for _, spec in ipairs(variants) do
    local item = copy('item', spec)
    item.place_result, item.subgroup = spec.id, subgroup
    item.order = 'a[storage]-' .. spec.order .. '[' .. spec.id .. ']'
    item.pictures = nil
    local entity = copy(spec.kind, spec)
    entity.inventory_size = 1
    -- Preserve the owner's quality and logistic rules, including a separate trash
    -- inventory. Do not pipette, mine or automatically upgrade into a full-size chest.
    entity.next_upgrade = nil
    entity.placeable_by = {item = spec.id, count = 1}
    entity.minable = entity.minable or {mining_time = 0.2}
    entity.minable.results = nil
    entity.minable.result, entity.minable.count = spec.id, 1

    local recipe = copy('recipe', spec)
    recipe.results = {ingredient(spec.id, 1)}
    recipe.main_product = spec.id
    recipe.ingredients = ingredients(spec.mode)
    recipe.subgroup, recipe.order = nil, nil
    recipe.recycle_to_ingredients_of = nil
    recipe.enabled = false
    data:extend({item, entity, recipe})
    local unlocked = false
    for _, name in ipairs(spec.tech) do
        if unlock(data.raw.technology[name], spec.id) then unlocked = true end
    end
    if not unlocked then
        -- Do not grant early access if an overhaul retired both normal unlocks.
        -- Follow the full-size chest's actual unlocks instead, if any remain.
        for _, tech in ipairs(donor_technologies(spec.base)) do
            unlock(tech, spec.id)
            unlocked = true
        end
        if not unlocked then log('OSHA Mini Containers: no unlock for ' .. spec.id) end
    end
end
