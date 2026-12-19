-- Reforged Paranoidal: super-hives ("супер-ульи").
--
-- In Beta 8 the "Super Hive" was the Bob super spawner (10000 health, 1 health per tick) that kept a share of its
-- autoplaced nests through the Rampant replacement. Now it is a building of every Rampant faction with a hive
-- (libs/Constants.lua, prototypes/SwarmUtils.lua buildSuperHive): tiers 1-10, 3x the health of the hive (at least 10000: 10000-270000), 60-120 health per
-- second, spawns about one level above a hive, faction resistances plus a bonus, a glow of the faction colour, a brood on death and
-- Bob artifacts as loot.
--  * origin: a nest placed by Rampant (a new chunk, an expansion or the growth of a base) becomes a super-hive with a
--    chance from the start of the game: 50% with a resource (ore, oil...) within RESOURCE_RADIUS, else 0.4% at 0%
--    evolution and 1.2% at 100%;
--    a hive chosen by the base evolution grows into one with EVOLVE_CHANCE. Always: not near the map centre early
--    (START_DISTANCE shrinks with the evolution), no player entity within PLAYER_RADIUS, MIN_SPACING from another
--    super-hive of the surface and at most LIMIT_BASE + LIMIT_EVO x evolution of them per surface;
--  * it is a nest of its base for the AI (squads, activeness, champions), changes its faction with the base mutations
--    and its level with the base level, as the other buildings do;
--  * looks: bigger than a hive of its level (prototype), an aura drawn by this script: a soft glow of the faction
--    colour (constants.superHiveAuraColor) that fades out at the aura radius, no ring; a light of the same colour at
--    night (prototype) and a blue map colour (prototype);
--  * heart of the nest: after at least PULSE_TICKS it heals nearby damaged nests and worms of its force; a heal makes
--    the aura flare up and fade;
--  * the lair of the champions (libs/Champions.lua): an hour boss always, a champion with 50% leaves from a random
--    super-hive within reach of its target and comes back to it to regenerate; its unit and faction come from a random
--    ordinary nest around, as without a super-hive. Without a super-hive near the target 3 of 4 hour bosses do not
--    come;
--  * death: a brood of units one tier up (prototype), Bob artifacts, AI points for revenge, a chat line with the
--    place and an avenger: a champion (an hour boss for tier 7+) from the nests near the base (control.lua).
-- Map setting rampantFixed--superHives switches new super-hives; living ones keep working.
-- Data: universe.superHives, created on first use.

if superHivesG then
    return superHivesG
end
local superHives = {}

local constants = require("Constants")
local foreignEnemies = require("ForeignEnemies")
local hiveClock = require("HiveClock")
local colonyLife = require("ColonyLife")

local isForeign = foreignEnemies.isForeign

local mRandom = math.random
local mMin = math.min
local mMax = math.max
local mFloor = math.floor

superHives.SETTING = "rampantFixed--superHives"

local BASE_CHANCE = 0.004           -- per nest placed by Rampant, at 0% evolution
local EVO_CHANCE = 0.008            -- added at 100% evolution
local RESOURCE_CHANCE = 0.5         -- with a resource within RESOURCE_RADIUS of the nest
local RESOURCE_RADIUS = 40
local EVOLVE_CHANCE = 0.3           -- a hive picked by the base evolution grows into a super-hive
local MIN_SPACING = 224             -- tiles between super-hives of a surface
local START_DISTANCE = 320          -- from the map centre at 0% evolution...
local MIN_START_DISTANCE = 96       -- ...down to this at 100%
local PLAYER_RADIUS = 96            -- no entity of a force at war with the enemy within
local LIMIT_BASE = 6                -- super-hives per surface at 0% evolution...
local LIMIT_EVO = 36                -- ...plus this at 100%
local PULSE_TICKS = 300             -- earliest next pulse; a shared saturated queue can delay it
local HEART_RADIUS = 28
local HEAL_SHARE = 0.025            -- of the max health of a nest or worm per pulse...
local HEAL_FLAT = 25                -- ...plus this
local HEAL_TARGETS = 40             -- per pulse
local PULSES_PER_UPDATE = 4         -- superHives.update runs every 30 ticks (control.lua)
local STEPS_PER_UPDATE = 12
local DEATH_POINTS = constants.RECOVER_NEST_COST * 3
local HOUR_BOSS_TIER = 7            -- the avenger of a super-hive of this tier and above is an hour boss
local FALLEN_COLOR = {r = 0.45, g = 0.75, b = 1}
-- aura: the champion glow sprite, a soft radial gradient of 128 px (radius 2 tiles at scale 1, prototypes/Champions.lua)
-- whose alpha is below 10% in its outer quarter, so a glow of AURA_REACH x the aura radius fades out at the aura radius
local AURA_GLOW_SPRITE = "rampantFixed-champion-glow"
local AURA_RADIUS_K = 0.8           -- aura radius / selection width
local AURA_REACH = 1.25             -- glow radius / aura radius
local AURA_BRIGHTNESS = 0.6         -- colour of the glow...
local AURA_ALPHA = 0.3              -- ...over its alpha: partly additive, so it shines over the ground
local FLARE_STEPS = {15, 30, 45}    -- a heal: layers of this lifetime (ticks) over the aura, they go out one by one
local FLARE_BRIGHTNESS = 0.25       -- per layer
local AURA_VERSION = 2              -- record.aura: 2 = the glow without a ring (true: the blue glow and ring of 9.02.14)
local HEALED_TYPES = {"unit-spawner", "turret"}

----------------------------------------------------------------------------------------------------------------------
-- data

local function getData(universe)
    local data = universe.superHives
    if not data then
        data = {records = {}, counts = {}}
        universe.superHives = data
    end
    return data
end

function superHives.isSuperHive(universe, name)
    local lookup = universe.buildingHiveTypeLookup
    return (lookup ~= nil) and (lookup[name] == "super-hive")
end
local isSuperHive = superHives.isSuperHive

-- the super-hive prototype of the faction at the level, nil if the faction has none
function superHives.prototypeName(universe, faction, lvl)
    local name = faction .. "-super-hive-v1-t" .. mMax(1, mMin(10, lvl or 1)) .. "-rampant"
    if universe.enemyAlignmentLookup and universe.enemyAlignmentLookup[name] then
        return name
    end
    return nil
end

local function forget(data, unitNumber)
    local record = data.records[unitNumber]
    if record then
        hiveClock.drop(data.clock, unitNumber)
        data.records[unitNumber] = nil
        local index = record.surfaceIndex
        if record.revision == (data.revisions and data.revisions[index]) then
            data.counts[index] = mMax(0, (data.counts[index] or 1) - 1)
        end
    end
end

-- A clear/delete invalidates the count immediately. The bounded sweep can
-- drop old records later without decrementing the next world's count.
function superHives.retireSurface(universe, index)
    local data = universe.superHives
    if not data then return end
    data.revisions = data.revisions or {}
    data.revisions[index] = (data.revisions[index] or 0) + 1
    data.counts[index] = nil
end

-- aura colour by faction (constants.superHiveAuraColor), built on first use from the startup faction set
local auraColors = {}

local function auraColor(universe, name)
    local faction = universe.enemyAlignmentLookup and universe.enemyAlignmentLookup[name]
    local color = faction and auraColors[faction]
    if not color then
        for _, entry in pairs(constants.FACTION_SET) do
            if entry.type == faction then
                color = constants.superHiveAuraColor(entry.tint, entry.tint2)
                break
            end
        end
        color = color or {r = 1, g = 1, b = 1}
        if faction then
            auraColors[faction] = color
        end
    end
    return color
end

-- a glow sprite under the super-hive, attached to it (goes and dies with it); tint premultiplied by brightness
local function drawGlow(entity, color, brightness, alpha, timeToLive)
    local box = entity.prototype.selection_box
    local radius = mMax(1, box.right_bottom.x - box.left_top.x) * AURA_RADIUS_K
    local scale = radius * AURA_REACH / 2
    return rendering.draw_sprite({
        sprite = AURA_GLOW_SPRITE,
        surface = entity.surface,
        target = entity,
        tint = {r = color.r * brightness, g = color.g * brightness, b = color.b * brightness, a = alpha},
        x_scale = scale,
        y_scale = scale,
        render_layer = "lower-object",
        time_to_live = timeToLive,
    })
end

local function drawAura(universe, record)
    local entity = record.entity
    drawGlow(entity, auraColor(universe, entity.name), AURA_BRIGHTNESS, AURA_ALPHA)
    record.aura = AURA_VERSION
end

-- the aura of 9.02.14 (blue glow and ring) was not kept in the records: drop every render object of this mod attached
-- to a super-hive once, the next updates draw the new aura (record.aura ~= AURA_VERSION)
local function dropOldAuras(data)
    data.auraVersion = AURA_VERSION
    local records = data.records
    -- auras drawn before the rename to Paranoidal-Rampant belong to the mod RampantFixed (now the save bridge)
    local owners = {script.mod_name}
    if script.active_mods["RampantFixed"] then
        owners[2] = "RampantFixed"
    end
    for _, owner in ipairs(owners) do
        for _, object in pairs(rendering.get_all_objects(owner)) do
            local kind = object.valid and object.type
            local target = ((kind == "sprite") or (kind == "circle")) and object.target
            local entity = target and target.entity
            if entity and entity.valid and entity.unit_number and records[entity.unit_number] then
                object.destroy()
            end
        end
    end
    for _, record in pairs(records) do
        record.aura = nil
    end
end

-- every creation path of Rampant structures (libs/BaseUtils.lua) calls this with the new entity
function superHives.register(universe, entity)
    if not (entity and entity.valid and isSuperHive(universe, entity.name)) then
        return
    end
    local unitNumber = entity.unit_number
    local data = getData(universe)
    if (not unitNumber) or data.records[unitNumber] then
        return
    end
    local index = entity.surface.index
    local position = entity.position
    data.records[unitNumber] = {
        entity = entity,
        surfaceIndex = index,
        revision = data.revisions and data.revisions[index],
        x = position.x,
        y = position.y,
        nextPulse = game.tick + mRandom(PULSE_TICKS)
    }
    data.counts[index] = (data.counts[index] or 0) + 1
    if data.auraVersion ~= AURA_VERSION then
        dropOldAuras(data)
    end
    local record = data.records[unitNumber]
    data.clock = data.clock or hiveClock.new()
    hiveClock.add(data.clock, unitNumber, record.nextPulse)
    drawAura(universe, record)
end

----------------------------------------------------------------------------------------------------------------------
-- placement

local function enabled()
    return settings.global[superHives.SETTING].value
end

local resourceQuery = {position = {x = 0, y = 0}, radius = RESOURCE_RADIUS, type = "resource", limit = 1}

-- a resource near the position (searched directly: on the first scan of a chunk Rampant knows no resources yet)
local function resourceNear(surface, position)
    resourceQuery.position.x = position.x
    resourceQuery.position.y = position.y
    return surface.count_entities_filtered(resourceQuery) > 0
end

-- forces at war with the enemy force (players), nil if none
local function hostileForces()
    local enemy = game.forces.enemy
    local result
    for _, force in pairs(game.forces) do
        if (force ~= enemy) and force.is_enemy(enemy) then
            result = result or {}
            result[#result + 1] = force
        end
    end
    return result
end

-- the cheap conditions first: limit, distance from the centre, spacing
local function placeAvailable(universe, map, position, evo)
    local surface = map.surface
    if not (surface and surface.valid) then
        return false
    end
    local index = surface.index
    local data = getData(universe)
    if (data.counts[index] or 0) >= (LIMIT_BASE + mFloor(LIMIT_EVO * evo)) then
        return false
    end
    local startDistance = START_DISTANCE - (START_DISTANCE - MIN_START_DISTANCE) * evo
    if ((position.x * position.x) + (position.y * position.y)) < (startDistance * startDistance) then
        return false
    end
    local spacing2 = MIN_SPACING * MIN_SPACING
    for _, record in pairs(data.records) do
        if record.surfaceIndex == index and record.entity and record.entity.valid
                and record.revision == (data.revisions and data.revisions[index]) then
            local dx = record.x - position.x
            local dy = record.y - position.y
            if ((dx * dx) + (dy * dy)) < spacing2 then return false end
        end
    end
    return true
end

-- no entity of a force at war with the enemy around
local function farFromPlayers(surface, position)
    local forces = hostileForces()
    if forces and (surface.count_entities_filtered({position = position, radius = PLAYER_RADIUS, force = forces,
                                                    limit = 1}) > 0) then
        return false
    end
    return true
end

-- a nest that Rampant places now (new chunk, expansion, growth) becomes a super-hive?
function superHives.rollPlacement(universe, map, position)
    if not enabled() then
        return false
    end
    local surface = map.surface
    local evo = game.forces.enemy.get_evolution_factor(surface)
    if not placeAvailable(universe, map, position, evo) then
        return false
    end
    local chance
    if resourceNear(surface, position) then
        chance = RESOURCE_CHANCE
    else
        chance = BASE_CHANCE + EVO_CHANCE * evo
    end
    local roll = mRandom()
    if roll >= chance then return false end
    return farFromPlayers(surface, position), roll
end

-- Recheck a displaced candidate before creating it. The original placement
-- roll still applies at the new resource distance. Evolution has its own roll.
function superHives.acceptMoved(universe, map, position, roll)
    local surface = map.surface
    local evo = game.forces.enemy.get_evolution_factor(surface)
    if not placeAvailable(universe, map, position, evo) then return false end
    if roll and roll >= BASE_CHANCE + EVO_CHANCE * evo and not resourceNear(surface, position) then
        return false
    end
    return farFromPlayers(surface, position)
end

-- a hive chosen by the base evolution grows into a super-hive?
function superHives.allowEvolve(universe, map, position)
    if (not enabled()) or (mRandom() >= EVOLVE_CHANCE) then
        return false
    end
    local evo = game.forces.enemy.get_evolution_factor(map.surface)
    return placeAvailable(universe, map, position, evo) and farFromPlayers(map.surface, position)
end

----------------------------------------------------------------------------------------------------------------------
-- heart of the nest

local HEAL_QUERY_LIMIT = 128
local GRID = 4
local CELL_SIZE = 2 * HEART_RADIUS / GRID
local HEAL_CELLS_PER_PULSE = 3
local CELL_QUERY_LIMIT = 64
local healQuery = {position = {x = 0, y = 0}, radius = HEART_RADIUS, force = "enemy", type = HEALED_TYPES,
    limit = HEAL_QUERY_LIMIT + 1}
local cellQuery = {area = {{0, 0}, {0, 0}}, force = "enemy", type = HEALED_TYPES, limit = CELL_QUERY_LIMIT}

local function healTargets(found, record, healed, x, y, size, slot)
    -- Advance independently in each cell, including the unsplit radius query.
    local first = record.healOffsets and record.healOffsets[slot] or 1
    if first > #found then first = 1 end
    for n = 0, #found - 1 do
        local i = first + n
        if i > #found then i = i - #found end
        local target = found[i]
        if target.valid and target ~= record.entity and not isForeign(target.name) then
            local eligible = true
            if x then
                -- A building may overlap two cells. Only its centre's cell
                -- heals it, and partitioning never extends the heart's radius.
                local p = target.position
                local dx, dy = p.x - record.x, p.y - record.y
                local right, bottom = x + size, y + size
                eligible = p.x >= x and (p.x < right or (p.x == right and dx == HEART_RADIUS))
                    and p.y >= y and (p.y < bottom or (p.y == bottom and dy == HEART_RADIUS))
                    and dx * dx + dy * dy <= HEART_RADIUS * HEART_RADIUS
            end
            if eligible then
                local maxHealth, health = target.max_health, target.health
                if health < maxHealth then
                    target.health = mMin(maxHealth, health + maxHealth * HEAL_SHARE + HEAL_FLAT)
                    healed = healed + 1
                    if healed >= HEAL_TARGETS then
                        record.healOffsets = record.healOffsets or {}
                        record.healOffsets[slot] = i < #found and i + 1 or 1
                        break
                    end
                end
            end
        end
    end
    return healed
end

local function pulse(universe, record, tick)
    record.nextPulse = tick + PULSE_TICKS
    local entity = record.entity
    local surface = entity.surface
    local healed = 0
    if not record.healCell then
        healQuery.position.x, healQuery.position.y = record.x, record.y
        local found = surface.find_entities_filtered(healQuery)
        healed = healTargets(found, record, 0, nil, nil, nil, 0)
        if #found > HEAL_QUERY_LIMIT then record.healCell = 0 end
    else
        -- Dense clusters rotate cells; never let the same full-health prefix
        -- starve an entire side of the hive. Recheck density after each sweep.
        local cell, part, subpart = record.healCell, record.healPart, record.healSubpart
        for _ = 1, HEAL_CELLS_PER_PULSE do
            local x = record.x - HEART_RADIUS + (cell % GRID) * CELL_SIZE
            local y = record.y - HEART_RADIUS + math.floor(cell / GRID) * CELL_SIZE
            local size = CELL_SIZE
            if part then
                size = size * 0.5
                x, y = x + (part % 2) * size, y + math.floor(part / 2) * size
                if subpart then
                    size = size * 0.5
                    x, y = x + (subpart % 2) * size, y + math.floor(subpart / 2) * size
                end
            end
            local area = cellQuery.area
            area[1][1], area[1][2] = x, y
            area[2][1], area[2][2] = x + size, y + size
            local found = surface.find_entities_filtered(cellQuery)
            if #found >= CELL_QUERY_LIMIT and not subpart then
                -- A 7x7 square can still clip more than 64 small worms.
                -- Split again within the same three-query budget, never heal a parent twice.
                if part then subpart = 0 else part = 0 end
            else
                if #found >= CELL_QUERY_LIMIT then record.saturated = (record.saturated or 0) + 1 end
                local slot = subpart and (GRID * GRID * 5 + cell * 16 + part * 4 + subpart + 1)
                    or (cell * 5 + (part and part + 2 or 1))
                healed = healTargets(found, record, healed, x, y, size, slot)
                if subpart and subpart < 3 then
                    subpart = subpart + 1
                else
                    subpart = nil
                    if part and part < 3 then part = part + 1 else cell, part = cell + 1, nil end
                end
            end
            if cell >= GRID * GRID or healed >= HEAL_TARGETS then break end
        end
        record.healCell, record.healPart, record.healSubpart = cell < GRID * GRID and cell or nil, part, subpart
    end
    if healed > 0 then
        local color = auraColor(universe, entity.name)
        for i = 1, #FLARE_STEPS do
            drawGlow(entity, color, FLARE_BRIGHTNESS, 0, FLARE_STEPS[i])
        end
    end
end

-- every 30 ticks (control.lua): a few records per call, dead ones are dropped
function superHives.update(universe, tick)
    local data = universe.superHives
    if not data then
        return
    end
    local records = data.records
    local key = data.iterator
    if (key ~= nil) and (records[key] == nil) then
        key = nil
    end
    if data.auraVersion ~= AURA_VERSION then
        dropOldAuras(data)
    end
    local clock = data.clock or hiveClock.new()
    data.clock = clock
    -- Admit legacy records and clean up script removals in the old bounded sweep.
    for _ = 1, STEPS_PER_UPDATE do
        local nextKey, record = next(records, key)
        if nextKey == nil then
            key = nil
            break
        end
        if not (record.entity and record.entity.valid) then
            forget(data, nextKey)       -- removed by a script without a death event (a mutation replaces it)
        else
            key = nextKey
            if record.aura ~= AURA_VERSION then
                drawAura(universe, record)  -- registered before the aura existed or with an old one
            end
            if universe.maps[record.surfaceIndex] then
                hiveClock.add(clock, nextKey, record.nextPulse)
            else
                hiveClock.drop(clock, nextKey)
            end
        end
    end
    data.iterator = key
    for _ = 1, PULSES_PER_UPDATE do
        local id, due = hiveClock.take(clock, tick)
        if not id then break end
        local record = records[id]
        local entity = record and record.entity
        if entity and entity.valid then
            local map = universe.maps[record.surfaceIndex]
            if map and map.surface == entity.surface then
                if entity.force.name == "enemy" then
                    record.lastDelay = tick - due
                    data.maxPulseDelay = mMax(data.maxPulseDelay or 0, record.lastDelay)
                    if universe.colonyOrders then colonyLife.heartbeat(map,entity,tick) end
                    pulse(universe, record, tick)
                else
                    record.nextPulse = tick + PULSE_TICKS
                end
                hiveClock.add(clock, id, record.nextPulse)
            end
        else
            forget(data, id)
        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- death and champions

-- on_entity_died of an enemy structure killed by another force (control.lua onDeath). Returns the kind of the avenger
-- ("champion" or "hourBoss") for a super-hive, nil otherwise.
function superHives.onDied(universe, map, entity)
    if not isSuperHive(universe, entity.name) then
        return nil
    end
    local data = universe.superHives
    if data and entity.unit_number then
        forget(data, entity.unit_number)
    end
    map.points = map.points + DEATH_POINTS
    if universe.aiPointsPrintGainsToChat then
        game.print(map.surface.name .. ": Очки: +" .. DEATH_POINTS .. ". [Суперулей потерян] Всего: "
            .. string.format("%.2f", map.points))
    end
    local surface = entity.surface
    local position = entity.position
    local gps = " [gps=" .. mFloor(position.x) .. "," .. mFloor(position.y) .. "," .. surface.name .. "]"
    for _, player in pairs(game.connected_players) do
        if player.surface.index == surface.index then
            player.print({"", {"description.rampantFixed--superHiveFallen"}, gps}, {color = FALLEN_COLOR})
        end
    end
    local tier = universe.buildingTierLookup and universe.buildingTierLookup[entity.name] or 1
    if tier >= HOUR_BOSS_TIER then
        return "hourBoss"
    end
    return "champion"
end

-- a random living super-hive of the map within range of the position, nil if none (the lair of the champions)
function superHives.randomNear(universe, map, position, range)
    local data = universe.superHives
    if not data then
        return nil
    end
    local index = map.surface.index
    if (data.counts[index] or 0) == 0 then
        return nil
    end
    local found
    local range2 = range * range
    for _, record in pairs(data.records) do
        if (record.surfaceIndex == index) and record.entity and record.entity.valid then
            local dx = record.x - position.x
            local dy = record.y - position.y
            if ((dx * dx) + (dy * dy)) <= range2 then
                found = found or {}
                found[#found + 1] = record.entity
            end
        end
    end
    return found and found[mRandom(#found)]
end

-- read-only snapshot; surfaceIndex optional
function superHives.report(universe, surfaceIndex)
    local result = {}
    local data = universe.superHives
    if not data then
        return result
    end
    for unitNumber, record in pairs(data.records) do
        local entity = record.entity
        if entity and entity.valid and ((not surfaceIndex) or (record.surfaceIndex == surfaceIndex)) then
            result[#result + 1] = {
                unitNumber = unitNumber, name = entity.name, surfaceIndex = record.surfaceIndex,
                position = {x = record.x, y = record.y}, health = entity.health, maxHealth = entity.max_health,
                lastDelay = record.lastDelay, saturated = record.saturated
            }
        end
    end
    return result
end

function superHives.limit(evo)
    return LIMIT_BASE + mFloor(LIMIT_EVO * evo)
end

superHivesG = superHives
return superHives
