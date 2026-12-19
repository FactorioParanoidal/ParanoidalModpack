local good = {
    'efficiency-module-3', 'quality-module-3', 'speed-module-3', 'productivity-module-3',
    'utility-science-pack', 'space-science-pack', 'power-armor-mk2', 'battery-mk2-equipment',
    'fission-reactor-equipment', 'fusion-reactor-equipment', 'nuclear-reactor', 'battery-mk3-equipment',
    'big-mining-drill', 'foundry', 'rocket-turret', 'tesla-turret',
}
local common = {
    'transport-belt', 'splitter', 'underground-belt', 'solid-fuel', 'copper-plate', 'iron-plate', 'steel-plate',
    'iron-gear-wheel', 'electronic-circuit', 'logistic-science-pack', 'logistic-science-pack',
    'automation-science-pack', 'piercing-rounds-magazine',
}
local advanced = {
    'fast-splitter', 'fast-underground-belt', 'accumulator', 'steel-furnace', 'electric-mining-drill',
    'speed-module', 'efficiency-module', 'productivity-module', 'advanced-circuit', 'construction-robot',
    'logistic-robot', 'electric-engine-unit', 'chemical-science-pack', 'utility-science-pack',
    'production-science-pack', 'processing-unit', 'substation', 'roboport', 'solar-panel', 'bulk-inserter',
    'rocket-fuel', 'electric-furnace', 'gun-turret', 'light-oil-barrel', 'crude-oil-barrel', 'petroleum-gas-barrel',
}
local weapons = {
    'rocket-launcher', 'rocket', 'explosive-rocket', 'cluster-grenade', 'cannon-shell', 'explosive-cannon-shell',
    'artillery-turret', 'artillery-shell', 'flamethrower-turret', 'flamethrower-ammo', 'laser-turret', 'poison-capsule',
}
local bulk = {}
for i = 1, 6 do bulk[good[i]] = true end

local function potions()
    if not script.active_mods.RPGsystem then return end
    local api = remote.interfaces.RPG
    if api and api.get_potions_list then return remote.call('RPG', 'get_potions_list') end
end

local function exclusions(names)
    if not names then return end
    local blocked = {}
    for _, name in ipairs(names) do blocked[name] = true end
    return blocked
end

-- Preserve repeated names: they are repeated chances, not a set.
local function available(entries, blocked, list)
    list = list or {}
    if entries then
        for _, name in ipairs(entries) do
            if not (blocked and blocked[name]) and prototypes.item[name] then list[#list + 1] = name end
        end
    end
    return list
end

function create_a_loot_chest(surface, position)
    local name = 'crash-site-chest-' .. math.random(2)
    if not prototypes.entity[name] then return end
    local pos = surface.find_non_colliding_position(name, position, 5, 2)
    if pos then return surface.create_entity{name = name, force = game.forces.neutral, position = pos} end
end

function add_good_loot(chest, n)
    if not (chest and chest.valid) or n < 1 then return end
    local loot = available(potions(), nil, available(good))
    if #loot == 0 then return end
    local name = loot[math.random(#loot)]
    chest.insert{name = name, count = math.random(n) * (bulk[name] and 5 or 1)}
end

local subgroups = {transport = true, gun = true, armor = true, equipment = true,
    ['military-equipment'] = true, ['utility-equipment'] = true, turret = true}
local quality_items
local function quality_pool(blocked)
    -- Immutable prototype catalogue, local to this control instance. Filtering
    -- one chest never alters the list used for the next chest.
    if not quality_items then
        quality_items = {}
        for name, proto in pairs(prototypes.item) do
            if not proto.hidden and (proto.group.name == 'production' or subgroups[proto.subgroup.name])
                and not (name:find('blueprint') or name:find('planner') or name:find('repair') or name:find('pipe') or name:find('pistol')) then
                quality_items[#quality_items + 1] = name
            end
        end
    end
    if not blocked then return quality_items end
    local list = {}
    for _, name in ipairs(quality_items) do if not blocked[name] then list[#list + 1] = name end end
    return list
end

function add_quality_loot(chest, n, max_level, blocked)
    if not (chest and chest.valid) or n < 1 then return end
    local items = quality_pool(blocked)
    if #items == 0 then return end
    local qualities = get_quality_names(max_level)
    for _ = 1, n do
        local quality
        if #qualities > 0 then quality = qualities[math.random(math.random(#qualities))].name end
        chest.insert{name = items[math.random(#items)], count = math.random(n), quality = quality}
    end
end

function create_random_loot_on_position(surface, position, dif, exclude_items)
    local chest = create_a_loot_chest(surface, position)
    if chest then AddSomeRandomLoot(chest, dif, exclude_items) end
end

function create_random_loot_on_chunk(event, dif, exclude_items)
    local origin = event.area.left_top
    local pos = {x = origin.x + math.random(0, 31), y = origin.y + math.random(0, 31)}
    create_random_loot_on_position(event.surface, pos, dif, exclude_items)
end

local function award(chest, pool, minimum, maximum)
    if #pool == 0 then return end
    local name = pool[math.random(#pool)]
    local count = maximum and math.random(minimum, maximum) or minimum
    chest.insert{name = name, count = count}
end

function AddSomeRandomLoot(chest, dif, exclude_items)
    if not (chest and chest.valid) then return end
    dif = math.max(0, math.floor(dif or 0))
    local blocked = exclusions(exclude_items)
    local basic = available(common, blocked)
    local extras = available(potions(), blocked)
    for _ = 1, math.random(2) do
        award(chest, basic, math.max(1, 20 - dif), math.max(1, 100 - dif))
    end
    if math.random(2 + dif) == 1 then award(chest, available(advanced, blocked), 2, math.max(2, 20 - dif)) end
    if math.random(3 + dif) == 1 then award(chest, available(weapons, blocked), 1, 4) end
    if #extras > 0 then
        for _ = 1, math.random(4) do
            if math.random(3 + dif) == 1 then award(chest, extras, 1) end
        end
    end
    add_quality_loot(chest, 1, nil, blocked)
end
