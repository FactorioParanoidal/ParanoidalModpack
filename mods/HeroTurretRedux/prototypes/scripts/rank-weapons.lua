local M = {}
local ranges, guns = {}, {}
local function remember(category, distance)
    if category and distance and distance > (ranges[category] or 0) then ranges[category] = distance end
end
local function remember_attack(attack, distance)
    remember(attack.ammo_category, distance)
    if attack.ammo_categories then
        for _,category in ipairs(attack.ammo_categories) do remember(category, distance) end
    end
end

local function each(value, fn, ...)
    if not value then return end
    if value[1] then
        for _,entry in ipairs(value) do fn(entry, ...) end
    else fn(value, ...) end
end
local function scale_delivery(delivery, factor, seen, attack)
    if seen[delivery] then return end
    seen[delivery] = true
    for _,field in ipairs({'max_length','max_range'}) do
        if delivery[field] then
            delivery[field] = delivery[field] * factor
            if attack then remember_attack(attack, delivery[field]) end
        end
    end
end
local function scale_action(action, factor, seen, attack)
    if seen[action] then return end
    seen[action] = true
    if attack then
        if action.range then action.range = action.range * factor end
        if action.width then action.width = action.width * factor end
    end
    each(action.action_delivery, scale_delivery, factor, seen, attack)
end
local function scale_attack(attack, bonus, railgun, gun)
    if attack.cooldown then attack.cooldown = attack.cooldown / bonus.firerate end
    if attack.range and not railgun then attack.range = attack.range * bonus.range end
    local action = attack.ammo_type and attack.ammo_type.action
    if action then
        local owner
        if not gun then owner = attack end
        each(action, scale_action, bonus.range, {}, owner)
    elseif not gun then remember_attack(attack, attack.range) end
end

function M.apply(entity, rank, bonus, railgun)
    if entity.attack_parameters then scale_attack(entity.attack_parameters, bonus, railgun, false) end
    if not entity.gun then return end
    local name = 'hero-turret-gun-' .. rank .. '-for-' .. entity.gun
    local gun = guns[name]
    if not gun then
        local original = data.raw.gun[entity.gun]
        if not (original and original.attack_parameters) then return end
        gun = table.deepcopy(original)
        gun.name, gun.localised_name, gun.localised_description = name, entity.localised_name, entity.localised_description
        gun.hidden, gun.hidden_in_factoriopedia = true, true
        scale_attack(gun.attack_parameters, bonus, false, true)
        guns[name] = gun
        data:extend({gun})
    end
    entity.gun = name
    local attack = gun.attack_parameters
    if attack.range then remember_attack(attack, attack.range * (entity.manual_range_modifier or 1)) end
end

-- The range limit is on an ammo item's deliveries. In 2.1 the category belongs to
-- the item, not to an individual AmmoType (which can vary by source type).
local raise_length = settings.startup['heroturrets-update-ammo-ranges'].value
local function raise_delivery(d, distance)
    if d.max_range and d.max_range < distance then d.max_range = distance end
    if raise_length and d.max_length and d.max_length < distance then d.max_length = distance end
end
local function raise_action(a, distance) each(a.action_delivery, raise_delivery, distance) end
local function raise_ammo(t, distance) each(t.action, raise_action, distance) end
function M.finish()
    if not next(ranges) then return end
    for _,item in pairs(data.raw.ammo) do
        local distance = ranges[item.ammo_category]
        if distance then each(item.ammo_type, raise_ammo, distance) end
    end
end
return M
