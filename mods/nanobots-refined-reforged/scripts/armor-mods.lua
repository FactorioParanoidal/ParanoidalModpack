local config = require('config')
ArmorMods = {}

local LAUNCH, PICKUP, TREES, FEED = 'equipment-bot-chip-launcher', 'equipment-bot-chip-items',
    'equipment-bot-chip-trees', 'equipment-bot-chip-feeder'
local COST = {[LAUNCH]=500, [PICKUP]=50, [TREES]=50, [FEED]=120}
local function has_chips(grid)
    for _, entry in ipairs(grid.get_contents()) do
        if COST[entry.name] then return true end
    end
    return false
end

local function ready_equipment(grid)
    local charged, shields = {}, {}
    for _, eq in ipairs(grid.equipment) do
        local name = eq.name
        if COST[name] and eq.energy >= COST[name] then
            local group = charged[name] or {}
            group[#group+1], charged[name] = eq, group
        elseif eq.type == 'energy-shield-equipment' and eq.shield < eq.max_shield * 0.75 then
            shields[#shields+1] = eq
        end
    end
    return charged, shields
end

local function available_bots(character, cell)
    local personal = cell.logistic_network
    local count = personal and personal.available_construction_robots or 0
    for _, network in pairs(character.surface.find_logistic_networks_by_construction_area(character.position, character.force)) do
        if network ~= personal then count = count + network.available_construction_robots end
    end
    return count
end

local function mark(player, character, chips, name, kind, budget)
    if not chips or budget <= 0 or not character.valid or player.character ~= character then return budget end
    local cell = character.logistic_cell
    if not (cell and cell.valid and cell.mobile) then return 0 end
    local range = math.floor(cell.construction_radius)
    local pdata = storage.players[player.index]
    local radius = math.min(range, pdata and pdata.ranges and pdata.ranges[name] or range)
    if radius <= 0 then return budget end
    local pos, force, surface = character.position, character.force, character.surface
    local area = {{pos.x-radius, pos.y-radius}, {pos.x+radius, pos.y+radius}}
    local targets = surface.find_entities_filtered{area=area, type=kind, to_be_deconstructed=false, limit=200}
    local i, cost = #targets, COST[name]
    for j = #chips, 1, -1 do
        local chip = chips[j]
        while i > 0 and budget > 0 and chip.valid and chip.energy >= cost do
            local target = targets[i]
            i = i - 1
            if target.valid and not target.to_be_deconstructed() and target.order_deconstruction(force) then
                budget = budget - 1
                -- order_deconstruction can run other mods immediately.
                if chip.valid then chip.energy = math.max(0, chip.energy - cost) end
                if not (player.valid and character.valid and player.character == character and character.force == force
                    and character.surface == surface) then return 0 end
            end
        end
        if i == 0 or budget <= 0 then break end
    end
    return budget
end

local function launch(player, character, capsule, proto)
    local spawned = {}
    for i = 1, capsule.qty do
        local robot = character.surface.create_entity{name=capsule.unit, position=character.position, force=player.force}
        if not (robot and robot.valid) then break end
        spawned[i] = robot
    end
    if #spawned ~= capsule.qty or player.remove_item{name=capsule.capsule, quality='normal', count=1} ~= 1 then
        for _, robot in ipairs(spawned) do if robot.valid then robot.destroy() end end
        return false
    end
    if proto.follows_player then
        for _, robot in ipairs(spawned) do robot.combat_robot_owner = character end
    end
    return true
end

local function defend(player, character, launchers)
    local capacity = player.force.maximum_following_robot_count + player.character_maximum_following_robot_count_bonus
    local remaining = capacity - #player.following_robots
    for _, launcher in ipairs(launchers) do
        for _, capsule in ipairs(config.COMBAT_ROBOTS) do
            if not launcher.valid or launcher.energy < COST[LAUNCH] then break end
            local item, robot = prototypes.item[capsule.capsule], prototypes.entity[capsule.unit]
            if item and item.type == 'capsule' and robot and robot.type == 'combat-robot' then
                local followers = robot.follows_player and capsule.qty or 0
                local count = player.get_item_count{name=capsule.capsule, quality='normal'}
                while count > 0 and (followers == 0 or remaining >= followers) and launcher.energy >= COST[LAUNCH] do
                    if not launch(player, character, capsule, robot) then break end
                    launcher.energy = launcher.energy - COST[LAUNCH]
                    remaining, count = remaining - followers, count - 1
                end
            end
        end
    end
end

local function food(player)
    for name, heal in pairs(config.FOOD) do
        local proto = prototypes.item[name]
        if proto and player.remove_item{name=name, quality='normal', count=1} == 1 then
            return math.max(10, heal), proto.localised_name
        end
    end
    return 10, {'nanobots.free-food'}
end

-- A feeder still able to supply a charge after the first shield reaches 75%
-- must be available to the next shield. Preserve the shield-first policy.
local function heal(player, character, feeders, shields)
    local index = #feeders
    local pos = character.position
    local shield_mode = #shields > 0
    local field = shield_mode and 'shield' or 'health'
    local line = shield_mode and 'nanobots.shield_line' or 'nanobots.health_line'
    for i = 1, math.max(1, #shields) do
        local target = shields[i] or character
        if target.valid then
            local maximum = shield_mode and target.max_shield or character.max_health
            while target.valid and target[field] < maximum * 0.75 do
                while index > 0 and (not feeders[index].valid or feeders[index].energy < COST[FEED]) do index = index - 1 end
                if index == 0 then return end
                local before = target[field]
                local amount, label = food(player)
                target[field] = math.min(maximum, before + amount * (shield_mode and 1.5 or 1))
                feeders[index].energy = feeders[index].energy - COST[FEED]
                local gained = target[field] - before
                if gained <= 0 then break end
                player.create_local_flying_text{text={line, math.ceil(gained), label}, color={r=0,g=1,b=0},
                    position={x=pos.x-1, y=pos.y}, surface=character.surface}
                pos.y = pos.y + 0.5
            end
        end
    end
end

function ArmorMods.prepare_chips(player, character)
    local cell = character.logistic_cell
    if not (cell and cell.mobile and cell.construction_radius > 0) then return end
    local grid = character.grid
    if not (grid and has_chips(grid)) then return end
    local charged, shields = ready_equipment(grid)
    if charged[LAUNCH] or charged[PICKUP] or charged[TREES] then
        local enemy = character.surface.find_nearest_enemy{position=character.position, max_distance=cell.construction_radius+10, force=character.force}
        if enemy and charged[LAUNCH] then defend(player, character, charged[LAUNCH])
        elseif not enemy and (charged[PICKUP] or charged[TREES]) then
            local remaining = mark(player, character, charged[PICKUP], PICKUP, 'item-entity', available_bots(character, cell))
            mark(player, character, charged[TREES], TREES, 'tree', remaining)
        end
    end
    if charged[FEED] and player.valid and character.valid and player.character == character and character.grid == grid then
        heal(player, character, charged[FEED], shields)
    end
end
return ArmorMods
