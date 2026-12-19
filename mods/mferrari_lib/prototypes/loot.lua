-- name, maximum, independent chance, potion-only chance
local rewards = {
    {"advanced-circuit", 3, 0.60},
    {"productivity-module-2", 3, 0.50}, {"productivity-module-3", 2, 0.25},
    {"efficiency-module-2", 3, 0.50}, {"efficiency-module-3", 2, 0.25},
    {"speed-module-2", 3, 0.50}, {"speed-module-3", 2, 0.25},
}
local potions = {
    {"rpg_level_up_potion", 2, 0.20, 0.10}, {"rpg_amnesia_potion", 1, 0.15, 0.10},
    {"rpg_small_xp_potion", 3, 0.50, 0.30}, {"rpg_big_xp_potion", 2, 0.20, 0.05},
    {"rpg_speed_potion", 2, 0.20, 0.10}, {"rpg_crafting_potion", 2, 0.20, 0.10},
}

local function add(list, entry, maximum)
    list[#list + 1] = {type = "item", name = entry[1], amount_min = 1,
        amount_max = maximum or entry[2], independent_probability = maximum and entry[4] or entry[3]}
end

local function with_potions(list, maximum)
    local capsules = data.raw.capsule
    if capsules then
        for _, entry in ipairs(potions) do
            if capsules[entry[1]] then add(list, entry, maximum) end
        end
    end
    return list
end

function get_mf_Loot(single)
    local loot = {}
    for _, entry in ipairs(rewards) do add(loot, entry) end
    return with_potions(loot)
end

function get_mf_loot_rpg_potion(max)
    return with_potions({}, max or 1)
end
