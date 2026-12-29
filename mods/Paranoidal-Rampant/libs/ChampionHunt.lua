-- Hunting behaviour of champions and hour bosses (libs/Champions.lua owns their life, health, retreat and looks).
--
-- Instead of running at the strongest wall a champion walks around the base outside the reach of its turrets, looks
-- for buildings nobody covers, tests the defence with short runs into the fire, then goes back along its own safe
-- path to the best place it has seen and strikes there. It creeps slowly and lunges at the speed of ordinary units.
-- An assault of the colony nearby is a cover: the champion strikes on another side. A repulse is remembered.
-- Characters, one per champion:
--  watcher   keeps its distance from a player, backs off when approached, follows when he leaves, then pounces
--  feigner   pretends to run and leads the player to its nest, where the ambush waits
--  saboteur  breaks a lonely pole or drill, hides nearby and waits for whoever comes to repair it
--  avenger   comes for the turret with most kills, later for whoever wounded it or destroyed a super-hive
--  commander (hour boss) calls a pack outside the fire and enters the battle after it
--  duelist   (hour boss) waits alone in the open. A fair fight keeps revenge squads away and winning it brings a
--            lull; shot from afar or by turrets, it steps back, calls the nests and comes with them
-- Company: while one champion holds the player's attention another goes round behind him. Champions gather around a
-- commander and attack from other sides. An hour boss does not retreat from its second heavy wound.
-- No extra health, damage, units or AI points: every called squad is a revenge squad at its usual price.
-- Runs once a second per champion. All state is in record (saved); the caches here hold prototype data only.

local hunt = {}

local constants = require("Constants")
local mapUtils = require("MapUtils")
local aiBrain = require("AIBrain")
local operations = require("FrontOperations")

local COMMAND, DISTRACTION = defines.command, defines.distraction
local SCENT = constants.BASE_DETECTION_PHEROMONE
local IMPASSABLE = constants.CHUNK_IMPASSABLE
local VECTORS, sectorOf = aiBrain.SECTOR_VECTORS, aiBrain.sectorOf
local mRandom, mMin, mMax, mFloor = math.random, math.min, math.max, math.floor

local APPROACH_TICKS = 36000    -- the way from the nest to the base
local HUNT_TICKS = 16200        -- 4.5 minutes of circling, counted from the edge of the fire
local PATIENCE_TICKS = 3600     -- a gap is not used before that: first look around
local WALK_TICKS = 1500         -- one leg
local STALK_TICKS = 4500
local CHALLENGE_TICKS = 5400
local HIDE_TICKS = 12600
local POUNCE_TICKS = 1800
local MUSTER_TICKS = 5400       -- a commander waits for its pack
local RALLY_TICKS = 3600
local CALL_TICKS = 3600
local FLANK_TICKS = 3600
local TRUCE_TICKS = 18000       -- the lull after a duel won
local TRAIL_LIFE = 10800        -- blood on the ground
local STEP = 40
local SIGHT = 90
local PATH_LIMIT = 64
local DAY_MARGIN, NIGHT_MARGIN = 14, 5     -- beyond the range of a turret
local TOO_FAR = 110             -- longer guns cannot be walked around, like artillery
local SCAR_RADIUS = 80
local COVER_RADIUS = 80

local TURRETS = {"ammo-turret", "electric-turret", "fluid-turret"}
local VALUES = {["rocket-silo"] = 8, reactor = 7, roboport = 6, lab = 6, generator = 5, beacon = 4, boiler = 4,
                ["assembling-machine"] = 4, furnace = 3, ["mining-drill"] = 3, radar = 3, ["storage-tank"] = 2,
                accumulator = 2, ["solar-panel"] = 2}
local VICTIMS = {"assembling-machine", "furnace", "mining-drill", "lab", "generator", "boiler", "solar-panel",
                 "accumulator", "radar", "roboport", "storage-tank", "rocket-silo", "reactor", "beacon"}
local LONELY = {"electric-pole", "mining-drill", "radar", "offshore-pump", "solar-panel"}
local MOBILE = {character = true, car = true, ["spider-vehicle"] = true}
local BAIT = {stalk = true, lure = true, pounce = true}     -- phases that hold the attention of a player

local TRAITS = {champion = {"watcher", "feigner", "saboteur", "avenger"}, hourBoss = {"commander", "duelist"}}
local LEANING = {fast = "watcher", wasp = "watcher", laser = "watcher",
                 electric = "saboteur", ["energy-thief"] = "saboteur", acid = "saboteur",
                 physical = "avenger", troll = "avenger", juggernaut = "avenger",
                 poison = "feigner", spawner = "feigner", arachnids = "feigner"}

-- directions relative to "towards the base", for one side of the walk
local AROUND = {0, 1, 2, 3, 4, -3, -2, -1}
local AWAY = {0, 1, -1, 2, -2}
local AHEAD = {0, 1, -1}

-- functions of libs/Champions.lua
local ensureGroup, orderAttack, pickTarget
function hunt.bind(group, attack, target)
    ensureGroup, orderAttack, pickTarget = group, attack, target
end

----------------------------------------------------------------------------------------------------------------------
-- geometry and the reach of the guns

local function distance2(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return dx * dx + dy * dy
end

local function turn(sector, n)
    return (sector - 1 + n) % 8 + 1
end

local rangeOf = {}
local function rangeByName(name)
    local range = rangeOf[name]
    if not range then
        local prototype = prototypes.entity[name]
        local attack = prototype and prototype.attack_parameters
        range = (attack and attack.range) or 24
        if range > TOO_FAR then
            range = 0
        end
        rangeOf[name] = range
    end
    return range
end

local queryRadius
local function longestReach()
    if not queryRadius then
        local longest = 24
        for _, turretType in ipairs(TURRETS) do
            for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = turretType}})) do
                longest = mMax(longest, rangeByName(name))
            end
        end
        queryRadius = mMin(180, longest * 1.5 + DAY_MARGIN)
    end
    return queryRadius
end

-- one search for all the points within radius of x, y; never saved
local function battery(map, x, y, radius, margin)
    local found = map.surface.find_entities_filtered({position = {x = x, y = y}, radius = longestReach() + radius,
                                                      type = TURRETS, force = map.universe.activePlayerForces})
    -- bolder in the dark
    margin = margin or ((map.surface.darkness > 0.5) and NIGHT_MARGIN or DAY_MARGIN)
    local list = {}
    for i = 1, #found do
        local turret = found[i]
        local range = rangeByName(turret.name)
        if range > 0 then
            local position = turret.position
            list[#list + 1] = {x = position.x, y = position.y, reach = range * (1 + 0.1 * turret.quality.level) + margin,
                               entity = turret}
        end
    end
    return list
end

local function covered(list, x, y)
    local count = 0
    for i = 1, #list do
        local gun = list[i]
        local dx, dy = gun.x - x, gun.y - y
        if dx * dx + dy * dy <= gun.reach * gun.reach then
            count = count + 1
        end
    end
    return count
end

local function guns(map, x, y, margin)
    return covered(battery(map, x, y, 0, margin), x, y)
end

local function exposed(map, entity)
    local position = entity.position
    return guns(map, position.x, position.y, 2) == 0
end

-- a free point of a known chunk, or nil
local function landing(map, record, x, y)
    local point = {x = x, y = y}
    local chunk = mapUtils.getChunkByPosition(map, point)
    if chunk == -1 then
        return nil
    end
    local name = record.entity.name
    if chunk.terrainPass == IMPASSABLE and not name:find("flyer", 1, true) then
        return nil
    end
    return map.surface.find_non_colliding_position(name, point, 12, 1), chunk
end

-- the first point in the given directions that no gun reaches
local function openPoint(map, record, from, sector, length, order)
    local list = battery(map, from.x, from.y, length + 12)
    for i = 1, #order do
        local vector = VECTORS[turn(sector, order[i])]
        local spot = landing(map, record, from.x + vector[1] * length, from.y + vector[2] * length)
        if spot and covered(list, spot.x, spot.y) == 0 then
            return spot
        end
    end
end

-- nearest player on the surface: the body (or its vehicle) and the distance
local function playerNear(map, position, range)
    local hostile = map.universe.activePlayerForceSet
    if not hostile then
        return nil
    end
    local best, nearest
    for _, player in pairs(game.connected_players) do
        local body = player.character
        if body and body.valid and body.surface == map.surface and hostile[player.force.name] then
            local d = distance2(body.position, position)
            if d <= range * range and ((not nearest) or d < nearest) then
                best, nearest = body, d
            end
        end
    end
    if best then
        return best.vehicle or best, math.sqrt(nearest)
    end
end

-- the player behind a character or at the wheel
local function playerOf(entity)
    if entity.type == "character" then
        return entity.player
    elseif entity.type == "car" or entity.type == "spider-vehicle" then
        local driver = entity.get_driver()
        if driver and driver.object_name == "LuaEntity" then
            return driver.player
        end
        return driver
    end
end

local function scarred(record, point)
    for _, scar in ipairs(record.scars or {}) do
        if distance2(scar, point) <= SCAR_RADIUS * SCAR_RADIUS then
            return true
        end
    end
    return false
end

local function companion(map, unitNumber)
    local other = unitNumber and map.universe.champions.units[unitNumber]
    if other and (not other.died) and (not other.paused) and other.entity and other.entity.valid
        and other.entity.surface == map.surface then
        return other
    end
end

----------------------------------------------------------------------------------------------------------------------
-- presence

-- Every character has a voice (prototypes/ChampionVoices.lua). Each player hears it from the side the champion is on,
-- also from beyond the screen, fainter with distance.
local function voice(map, record, key, tick)
    if key == "call" then
        if tick < (record.voiceTick or 0) then
            return
        end
        record.voiceTick = tick + 900
    end
    local path = "rampantFixed-voice-" .. ((key == "wound" and key) or ((record.trait or "watcher") .. "-" .. key))
    if not helpers.is_valid_sound_path(path) then
        return
    end
    local position = record.entity.position
    for _, player in pairs(game.connected_players) do
        if player.surface == map.surface then
            local ear = player.position
            local far = math.sqrt(distance2(ear, position))
            if far <= 260 then
                local from = {x = position.x, y = position.y}
                if far > 24 then
                    from.x = ear.x + (position.x - ear.x) * 24 / far
                    from.y = ear.y + (position.y - ear.y) * 24 / far
                end
                player.play_sound({path = path, position = from, volume_modifier = mMax(0.25, 1 - far / 300)})
            end
        end
    end
end

local function face(record, point)
    local position = record.entity.position
    local dx, dy = point.x - position.x, point.y - position.y
    if dx ~= 0 or dy ~= 0 then
        record.entity.orientation = (math.atan2(dx, -dy) / (2 * math.pi)) % 1
    end
end

-- creeps slowly, lunges at the speed of ordinary units of its kind
local function pace(record, fast)
    local gait = record.gait
    if gait and record.fast ~= fast then
        record.fast = fast
        record.entity.speed = fast and gait.fast or gait.slow
    end
end
hunt.pace = pace

-- drops that lead to the nest where a wounded champion recovers
function hunt.bleed(record)
    local entity = record.entity
    local position = entity.position
    for _ = 1, 3 do
        rendering.draw_circle({
            color = {r = 0.32, g = 0.02, b = 0.02, a = 0.65},
            radius = 0.12 + mRandom() * 0.3,
            filled = true,
            target = {x = position.x + mRandom() * 2 - 1, y = position.y + mRandom() * 2 - 1},
            surface = entity.surface,
            time_to_live = TRAIL_LIFE,
            draw_on_ground = true,
        })
    end
end

-- only the hour boss is announced, every line once
local function announce(map, record, key)
    if record.kind ~= "hourBoss" then
        return
    end
    record.said = record.said or {}
    if record.said[key] then
        return
    end
    record.said[key] = true
    for _, player in pairs(game.connected_players) do
        if player.surface == map.surface then
            player.print({"description.rampantFixed--championHour" .. key}, {color = {r = 0.85, g = 0.6, b = 0.35}})
        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- orders. Walking ignores enemies: the reaction to a hit is decided by the hunt, not by the engine

local function walk(record, h, point, tick)
    pace(record, false)
    local group = ensureGroup(record)
    group.set_command({type = COMMAND.go_to_location, destination = {x = point.x, y = point.y}, radius = 3,
                       distraction = DISTRACTION.none})
    group.start_moving()
    h.goal, h.legUntil = {x = point.x, y = point.y}, tick + WALK_TICKS
end

local function stand(record, ticks, lookAt)
    local group = ensureGroup(record)
    group.set_command({type = COMMAND.stop, ticks_to_wait = ticks, distraction = DISTRACTION.none})
    if lookAt then
        face(record, lookAt)
    end
end

-- a member that is already fighting obeys only an own command, not one of its group
local function slipAway(record, h, point, tick)
    pace(record, true)
    local group = record.group
    record.group = nil
    if group and group.valid then
        group.destroy()
    end
    record.entity.commandable.set_command({type = COMMAND.go_to_location, destination = {x = point.x, y = point.y},
                                           radius = 4, distraction = DISTRACTION.none})
    h.goal, h.legUntil = {x = point.x, y = point.y}, tick + WALK_TICKS
end

local function attackEntity(record, entity)
    pace(record, true)
    local group = ensureGroup(record)
    group.set_command({type = COMMAND.attack, target = entity, distraction = DISTRACTION.none})
    group.start_moving()
end

local function busy(record)
    local group = record.group
    return group and group.valid and group.has_command
end

local function reached(record, h)
    return distance2(record.entity.position, h.goal) <= 36
end

local function arrived(record, h, tick)
    if reached(record, h) or tick >= h.legUntil then
        return true
    end
    return record.group ~= nil and not busy(record)
end

local function resume(h, tick, calm)
    h.phase, h.goal, h.prey, h.mark = "roam", nil, nil, nil
    h.bait, h.boss, h.front, h.posted, h.flanker = nil, nil, nil, nil, nil
    h.rest = tick + 60
    if calm then
        h.look = tick + calm
    end
end

local function pounce(map, record, h, prey, tick)
    h.phase, h.prey, h.mark, h.goal = "pounce", prey, prey, nil
    h.pounceUntil, h.look = tick + POUNCE_TICKS, tick + 120
    attackEntity(record, prey)
    voice(map, record, "strike", tick)
    return true
end

-- the end of a hunt: from here on it is an ordinary attack of libs/Champions.lua
local function strike(map, record, tick, target, entity)
    record.hunt, record.commanding = nil, nil
    record.state, record.stateTick = "attack", tick
    if entity then
        local position = entity.position
        record.target = {x = position.x, y = position.y}
        attackEntity(record, entity)
    else
        if target then
            record.target = {x = target.x, y = target.y}
        end
        pace(record, true)
        orderAttack(record)
    end
    voice(map, record, "strike", tick)
end

-- Nests around its home and around itself are asked for revenge squads at the usual price. The first squads that can
-- be paid for come to the place of the call (libs/AIAttackWave.lua formVengenceSquad).
local function callNests(map, record, tick, squads, place)
    if record.calledTick and tick - record.calledTick < CALL_TICKS then
        return
    end
    record.calledTick = tick
    local queue = map.vengenceQueue
    local call = {x = place.x, y = place.y, untilTick = tick + 2400, left = squads, nests = {}}
    local called = 0
    for _, centre in ipairs({record.home, record.entity.position}) do
        local cx, cy = mFloor(centre.x / 32) * 32, mFloor(centre.y / 32) * 32
        for x = cx - 128, cx + 128, 32 do
            local column = map[x]
            if column then
                for y = cy - 128, cy + 128, 32 do
                    local chunk = column[y]
                    if chunk and called < 12 and (not call.nests[chunk]) and (map.chunkToNests[chunk] or 0) > 0 then
                        queue[chunk] = (queue[chunk] or 0) + 1
                        call.nests[chunk] = true
                        called = called + 1
                    end
                end
            end
        end
    end
    if called > 0 then
        map.championCall = call
    end
end

----------------------------------------------------------------------------------------------------------------------
-- choice of the way and of the victim

-- the sector towards the base: up the scent of the buildings, else to the known target
local function inward(map, record, h, position)
    local focus = h.focus or record.target
    local dx, dy = focus.x - position.x, focus.y - position.y
    if h.focus and dx * dx + dy * dy > 160 * 160 then
        return sectorOf(dx, dy)
    end
    local cx, cy = mFloor(position.x / 32) * 32, mFloor(position.y / 32) * 32
    local column = map[cx]
    local here = column and column[cy]
    local top = here and here[SCENT] or 0
    for i = -1, 1 do
        column = map[cx + i * 32]
        if column then
            for j = -1, 1 do
                local chunk = column[cy + j * 32]
                if chunk and chunk[SCENT] > top then
                    top, dx, dy = chunk[SCENT], i, j
                end
            end
        end
    end
    return sectorOf(dx, dy)
end

-- is there a building, and the most valuable one that no gun covers
local function victim(map, chunk, list)
    if (map.chunkToPlayerBase[chunk] or 0) <= 0 then
        return false
    end
    local found = map.surface.find_entities_filtered({area = {{chunk.x, chunk.y}, {chunk.x + 32, chunk.y + 32}},
        type = VICTIMS, force = map.universe.activePlayerForces, limit = 16})
    local best, top
    for i = 1, #found do
        local entity = found[i]
        local position = entity.position
        local value = VALUES[entity.type] or 1
        if ((not top) or value > top) and entity.destructible and covered(list, position.x, position.y) == 0 then
            best, top = {x = position.x, y = position.y}, value
        end
    end
    return #found > 0, best, top
end

local function walked(h, x, y)
    for _, point in ipairs(h.trail) do
        if (point.x - x) ^ 2 + (point.y - y) ^ 2 <= 400 then
            return true
        end
    end
    return false
end

local function addGap(h, place, value)
    for _, gap in ipairs(h.gaps) do
        if distance2(gap, place) <= 32 * 32 then
            if value > gap.value then
                gap.x, gap.y, gap.value, gap.leg = place.x, place.y, value, #h.path
            end
            return
        end
    end
    if #h.gaps < 8 then
        h.gaps[#h.gaps + 1] = {x = place.x, y = place.y, value = value, leg = #h.path}
    end
end

-- the clock of the hunt starts here, not at the nest
local function arrive(record, h, tick)
    if h.started then
        return
    end
    local position = record.entity.position
    h.started, h.untilTick = tick, tick + HUNT_TICKS
    h.path = {{x = position.x, y = position.y}}
end

-- One hand on the wall: straight to the base if nothing covers the way, else along the edge of the fire. A building
-- in a place no gun covers is the gap it was looking for.
local function nextLeg(map, record, h, tick)
    local position = record.entity.position
    local sector = inward(map, record, h, position)
    local list = battery(map, position.x, position.y, STEP * 1.6)
    if record.trait == "avenger" and not record.grudge then
        -- not wounded yet: the gun that has killed most of its kin
        local worst, most
        for i = 1, #list do
            local kills = list[i].entity.kills or 0
            if kills > (most or 0) then
                worst, most = list[i].entity, kills
            end
        end
        if worst then
            record.grudge = {entity = worst, weight = 0}
        end
    end
    for i = 1, #AROUND do
        local vector = VECTORS[turn(sector, AROUND[i] * h.side)]
        local x, y = position.x + vector[1] * STEP, position.y + vector[2] * STEP
        if not walked(h, x, y) then
            local spot, chunk = landing(map, record, x, y)
            if spot then
                local open = covered(list, spot.x, spot.y) == 0
                local built, place, value = false, nil, nil
                if open then
                    built, place, value = victim(map, chunk, list)
                end
                if i == 1 then
                    h.edge = built or not open
                end
                if built or not open then
                    arrive(record, h, tick)
                end
                if place then
                    addGap(h, place, value)
                end
                if open and not built then
                    return spot
                end
            end
        end
    end
end

-- who the avenger is after, if still there
local function grudgeTarget(map, record)
    local grudge = record.grudge
    if not grudge then
        return nil
    end
    if grudge.player then
        local player = game.get_player(grudge.player)
        local body = player and player.connected and player.character
        if body and body.valid and body.surface == map.surface then
            return body.vehicle or body
        end
        return nil      -- he may come back
    end
    local entity = grudge.entity
    if entity and entity.valid and entity.surface == map.surface then
        return entity
    end
    record.grudge = nil
end

-- The best place seen so far: worth of the building, or how little a test hurt, minus the way back to it. While the
-- colony attacks somewhere only the other sides count.
local function choose(record, h)
    local best, top
    local last = #h.path
    local function offer(spot, value)
        if scarred(record, spot) or (h.cover and distance2(h.cover, spot) <= COVER_RADIUS * COVER_RADIUS) then
            return
        end
        value = value - 0.4 * (last - mMin(last, spot.leg))
        if (not top) or value > top then
            best, top = spot, value
        end
    end
    for _, gap in ipairs(h.gaps) do
        offer(gap, gap.value)
    end
    for _, probe in ipairs(h.probes) do
        if not probe.shut then
            offer(probe, 2 - 20 * probe.hurt)
        end
    end
    return best
end

local function assault(map, record, h, tick)
    record.commanding = nil
    local enemy = (record.trait == "avenger") and grudgeTarget(map, record)
    if enemy then
        return strike(map, record, tick, nil, enemy)
    end
    local spot = choose(record, h)
    if spot then
        if #h.path > spot.leg then
            -- back along the safe path, not straight through the fire
            h.phase, h.goal, h.spot, h.back = "sneak", nil, spot, #h.path
            return
        end
        return strike(map, record, tick, spot)
    end
    if h.started then
        -- nothing better: the nearest edge of the base, not its strongest wall
        local position = record.entity.position
        local vector = VECTORS[inward(map, record, h, position)]
        return strike(map, record, tick, {x = position.x + vector[1] * 56, y = position.y + vector[2] * 56})
    end
    return strike(map, record, tick, pickTarget(map) or record.target)
end

local function nearestOf(map, position, radius, types, limit, accept)
    local found = map.surface.find_entities_filtered({position = position, radius = radius, type = types,
                                                      force = map.universe.activePlayerForces, limit = limit})
    local isProtected = map.universe.safeBuildings and aiBrain.field.isProtected
    local list = {}
    for i = 1, #found do
        local entity = found[i]
        if entity.destructible and entity.unit_number and not (isProtected and isProtected(entity)) then
            list[#list + 1] = {entity = entity, d = distance2(entity.position, position), n = entity.unit_number}
        end
    end
    table.sort(list, function(a, b) return a.d < b.d or (a.d == b.d and a.n < b.n) end)
    for i = 1, mMin(4, #list) do
        if (not accept) or accept(map, list[i].entity) then
            return list[i].entity
        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- the pack

local function squadsAround(map, place, rings, accept)
    local cx, cy = mFloor(place.x / 32) * 32, mFloor(place.y / 32) * 32
    local reach = rings * 32
    for x = cx - reach, cx + reach, 32 do
        local column = map[x]
        if column then
            for y = cy - reach, cy + reach, 32 do
                local squads = column[y] and map.chunkToSquad[column[y]]
                if squads then
                    for _, squad in pairs(squads) do
                        if squad.group and squad.group.valid and (not squad.settlers) and (not squad.retreated)
                            and accept(squad) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function fighting(squad)
    return squad.engageX ~= nil
end

local function packNear(map, position)
    return squadsAround(map, position, 2, function(squad)
        return distance2(squad.group.position, position) <= 56 * 56
    end)
end

-- back out of the fire, call the nests and come with them
local function startRally(map, record, h, tick)
    local position = record.entity.position
    local sector = turn(inward(map, record, h, position), 4)
    local spot = openPoint(map, record, position, sector, 40, AWAY) or h.safe
    h.phase, h.rallyUntil, h.packTick, h.mark, h.prey = "rally", tick + RALLY_TICKS, nil, nil, nil
    callNests(map, record, tick, record.kind == "hourBoss" and 3 or 1, spot)
    slipAway(record, h, spot, tick)
    voice(map, record, "call", tick)
end

-- another champion or an hour boss nearby; true if the hunt changed its phase
local function company(map, record, h, tick)
    if record.kind ~= "champion" or tick < (h.mates or 0) then
        return false
    end
    h.mates = tick + 180
    local position = record.entity.position
    for unitNumber in pairs(map.universe.champions.units) do
        local other = companion(map, unitNumber)
        if other and other ~= record and other.hunt and other.state == "hunt" then
            local o = other.hunt
            local d = distance2(other.entity.position, position)
            if other.kind == "hourBoss" then
                if other.commanding and d <= 400 * 400 then
                    o.guard = (o.guard or 0) + 1
                    h.phase, h.goal, h.boss, h.slot, h.posted = "escort", nil, unitNumber, o.guard, nil
                    return true
                end
            elseif BAIT[o.phase] and (not o.flanker) and o.mark and o.mark.valid and d <= 220 * 220 then
                o.flanker = record.unitNumber
                h.phase, h.goal, h.bait, h.flankUntil = "flank", nil, unitNumber, tick + FLANK_TICKS
                h.look = 0
                return true
            end
        end
    end
    return false
end

----------------------------------------------------------------------------------------------------------------------
-- phases

local phases = {}

-- a player in sight; true if the hunt changed its phase
local function notice(map, record, h, tick)
    if tick < (h.look or 0) then
        return false
    end
    h.look = tick + 120
    local body, far = playerNear(map, record.entity.position, SIGHT)
    if not body then
        return false
    end
    local trait = record.trait
    if trait == "watcher" then
        h.phase, h.goal, h.mark, h.stalkUntil = "stalk", nil, body, tick + STALK_TICKS
        voice(map, record, "call", tick)
        return true
    elseif trait == "feigner" then
        if far > 50 then
            return false
        end
        h.phase, h.goal, h.mark, h.lures, h.alone = "lure", nil, body, 0, 0
        voice(map, record, "call", tick)
        return true
    end
    local range = (trait == "duelist" and 45) or (trait == "commander" and 14) or (trait == "saboteur" and 18) or 28
    return far <= range and exposed(map, body) and pounce(map, record, h, body, tick)
end

function phases.roam(map, record, h, tick)
    if company(map, record, h, tick) or notice(map, record, h, tick) then
        return
    end
    if h.goal then
        if not arrived(record, h, tick) then
            return
        end
        local goal = h.goal
        if distance2(record.entity.position, goal) <= 100 then
            h.safe = goal
            if h.started and #h.path < PATH_LIMIT then
                h.path[#h.path + 1] = goal
            end
        end
        h.trail[#h.trail + 1] = goal
        if #h.trail > 8 then
            table.remove(h.trail, 1)
        end
        h.goal = nil
        h.steps = h.steps + 1
        if h.edge then
            -- stops at the edge of the fire and stares at whoever is there
            local body = playerNear(map, record.entity.position, 200)
            h.rest = tick + mRandom(120, 300)
            stand(record, 420, body and body.position or record.target)
            if mRandom(3) == 1 then
                voice(map, record, "call", tick)
            end
        end
        return
    end
    if tick < (h.rest or 0) then
        return
    end

    local trait = record.trait
    local proud = (trait == "commander") or (trait == "duelist")
    if tick >= h.untilTick or h.blocked >= 4 or ((not proud) and #h.probes >= 3)
        or ((not proud) and h.started and (h.cover or tick - h.started >= PATIENCE_TICKS) and choose(record, h)) then
        return assault(map, record, h, tick)
    end

    local position = record.entity.position
    if trait == "avenger" then
        local enemy = grudgeTarget(map, record)
        if enemy then
            local place = enemy.position
            h.focus = {x = place.x, y = place.y}
            if h.started and h.steps >= 2 and distance2(place, position) <= 160 * 160
                and ((not MOBILE[enemy.type]) or exposed(map, enemy)) then
                return strike(map, record, tick, nil, enemy)
            end
        end
    elseif trait == "saboteur" and (h.jobs or 0) < 2 and tick >= (h.nextJob or 0) then
        h.nextJob = tick + 600
        local entity = nearestOf(map, position, 80, LONELY, 24, exposed)
        if entity then
            local place = entity.position
            h.jobs = (h.jobs or 0) + 1
            h.phase, h.prey, h.site, h.jobUntil = "sabotage", entity, {x = place.x, y = place.y}, tick + 3600
            attackEntity(record, entity)
            return
        end
    elseif trait == "commander" and h.edge and h.started and (#h.probes >= 1 or h.steps >= 8) then
        h.phase, h.musterUntil, record.commanding = "command", tick + MUSTER_TICKS, true
        callNests(map, record, tick, 3, position)
        voice(map, record, "call", tick)
        stand(record, 7200, record.target)
        return
    elseif trait == "duelist" and h.edge and h.steps >= (h.nextChallenge or 1) then
        h.phase, h.nextChallenge, h.challengeUntil = "challenge", h.steps + 3, tick + CHALLENGE_TICKS
        h.challenges = (h.challenges or 0) + 1
        announce(map, record, "Duel")
        voice(map, record, "call", tick)
        stand(record, CHALLENGE_TICKS, record.target)
        return
    end

    if h.edge and h.steps >= (h.nextProbe or 2) and (trait ~= "duelist" or h.challenges) then
        -- a short run into the fire: how much does it hurt here?
        h.nextProbe = h.steps + 3
        local vector = VECTORS[inward(map, record, h, position)]
        local spot = landing(map, record, position.x + vector[1] * 28, position.y + vector[2] * 28)
        if spot then
            h.phase, h.pool, h.home = "probe", record.pool, {x = position.x, y = position.y}
            h.beyond = {x = position.x + vector[1] * 56, y = position.y + vector[2] * 56}
            walk(record, h, spot, tick)
            pace(record, true)
            return
        end
    end

    local spot = nextLeg(map, record, h, tick)
    if spot then
        walk(record, h, spot, tick)
    else
        h.blocked, h.side, h.trail = h.blocked + 1, -h.side, {}
        h.rest = tick + 180
    end
end

function phases.probe(_, record, h, tick)
    local hurt = (h.pool - record.pool) / record.poolMax
    if hurt < 0.05 and not arrived(record, h, tick) then
        return
    end
    -- a place it could not enter is closed, not weak
    h.probes[#h.probes + 1] = {x = h.beyond.x, y = h.beyond.y, hurt = hurt, leg = #h.path,
                               shut = hurt < 0.05 and not reached(record, h)}
    h.phase = "roam"
    slipAway(record, h, h.home, tick)
end

function phases.sneak(map, record, h, tick)
    if h.goal and not arrived(record, h, tick) then
        return
    end
    h.goal = nil
    if h.back > h.spot.leg and h.back > 1 then
        h.back = h.back - 1
        walk(record, h, h.path[h.back], tick)
    else
        strike(map, record, tick, h.spot)
    end
end

function phases.pounce(map, record, h, tick)
    local prey = h.prey
    if record.duel then
        map.duelTruce = tick + 900
    end
    if record.duel and tick >= h.pounceUntil then
        h.pounceUntil = tick + POUNCE_TICKS     -- a duel has no time limit, only distance and guns end it
    end
    if record.duel and prey and prey.valid and prey.surface == map.surface and (not busy(record))
        and (h.tries or 0) < 5 then
        h.tries = (h.tries or 0) + 1        -- a failed path is not the end of the duel
        attackEntity(record, prey)
    end
    if not (prey and prey.valid) or prey.surface ~= map.surface or tick >= h.pounceUntil or not busy(record)
        or distance2(prey.position, record.entity.position) > 80 * 80 then
        record.duel = nil
        return resume(h, tick)
    end
    if tick >= h.look then
        h.look = tick + 120
        if not exposed(map, prey) then
            -- the prey reached its guns: not into the fire after it
            record.duel = nil
            resume(h, tick, 900)
            slipAway(record, h, h.safe, tick)
        end
    end
end

function phases.stalk(map, record, h, tick)
    if tick < (h.look or 0) then
        return
    end
    h.look = tick + 120
    local position = record.entity.position
    local body, far = playerNear(map, position, 130)
    if not body then
        return resume(h, tick)
    end
    h.mark = body
    -- closer at night; every shot from the player makes it warier
    local keep = ((map.surface.darkness > 0.5) and 26 or 42) + (h.shy or 0)
    if tick >= h.stalkUntil or far < 14 then
        if exposed(map, body) then
            return pounce(map, record, h, body, tick)
        end
        return resume(h, tick, 1800)
    end
    local place = body.position
    local dx, dy = position.x - place.x, position.y - place.y
    if far < keep - 10 then
        local spot = openPoint(map, record, position, sectorOf(dx, dy), 24, AWAY)
        if spot then
            walk(record, h, spot, tick)
            pace(record, true)
        elseif exposed(map, body) then
            pounce(map, record, h, body, tick)       -- cornered
        end
    elseif h.goal and not arrived(record, h, tick) then
        return
    elseif far > keep + 12 then
        local spot = openPoint(map, record, position, sectorOf(-dx, -dy), mMin(STEP, far - keep), AHEAD)
        if spot then
            walk(record, h, spot, tick)
        else
            h.goal = nil
            stand(record, 240, place)
        end
    else
        h.goal = nil
        stand(record, 240, place)
    end
end

function phases.lure(map, record, h, tick)
    if h.goal and not arrived(record, h, tick) then
        return
    end
    h.goal = nil
    local position = record.entity.position
    local body, far = playerNear(map, position, 110)
    if not body then
        return resume(h, tick)
    end
    h.mark = body
    if h.lures >= 5 or distance2(position, record.home) <= 48 * 48 then
        if far <= 60 and exposed(map, body) then
            callNests(map, record, tick, 2, position)
            return pounce(map, record, h, body, tick)
        end
        return resume(h, tick, 1800)
    end
    if far > 42 then
        -- nobody follows: it stops and looks back, but not for long
        if h.alone == 0 then
            stand(record, 1200, body.position)
            voice(map, record, "call", tick)
        end
        h.alone = h.alone + 1
        if h.alone > 15 then
            resume(h, tick, 1800)
        end
        return
    end
    h.alone, h.lures = 0, h.lures + 1
    local home = record.home
    local spot = openPoint(map, record, position, sectorOf(home.x - position.x, home.y - position.y), 36, AWAY)
    walk(record, h, spot or home, tick)
    pace(record, far < 20)
end

function phases.sabotage(map, record, h, tick)
    if h.prey and h.prey.valid then
        if tick >= h.jobUntil or not busy(record) then
            resume(h, tick)
        end
        return
    end
    -- done: hide on the side of its nest and wait for the repair
    local home = record.home
    local spot = openPoint(map, record, h.site, sectorOf(home.x - h.site.x, home.y - h.site.y), 36, AWAY)
    if not spot then
        return resume(h, tick)
    end
    h.phase, h.prey, h.hideUntil = "hide", nil, tick + HIDE_TICKS
    walk(record, h, spot, tick)
end

function phases.hide(map, record, h, tick)
    if h.goal and arrived(record, h, tick) then
        h.goal = nil
        stand(record, HIDE_TICKS, h.site)
    end
    if tick >= h.hideUntil then
        return resume(h, tick)
    end
    local body = playerNear(map, h.site, 24)
    if body and exposed(map, body) then
        pounce(map, record, h, body, tick)
    end
end

-- another champion holds the attention of the player: go round and come from behind
function phases.flank(map, record, h, tick)
    if tick < (h.look or 0) then
        return
    end
    h.look = tick + 60
    local bait = companion(map, h.bait)
    local o = bait and bait.hunt
    local body = o and BAIT[o.phase] and o.mark
    if not (body and body.valid) or body.surface ~= map.surface or tick >= h.flankUntil then
        return resume(h, tick)
    end
    local place, position, other = body.position, record.entity.position, bait.entity.position
    local ax, ay = position.x - place.x, position.y - place.y
    local bx, by = other.x - place.x, other.y - place.y
    local far, away = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
    if o.phase == "pounce" and far <= 75 and exposed(map, body) then
        return pounce(map, record, h, body, tick)
    end
    local sameSide = (ax * bx + ay * by) > 0.3 * far * away
    if (not sameSide) and far <= 48 then
        if exposed(map, body) then
            o.stalkUntil, o.look = tick, 0      -- both at once
            return pounce(map, record, h, body, tick)
        end
        return resume(h, tick, 900)
    end
    if h.goal and not arrived(record, h, tick) then
        return
    end
    local behind = sectorOf(-bx, -by)
    if sameSide then
        -- past his side first, the nearer one
        local left, right = VECTORS[turn(behind, -2)], VECTORS[turn(behind, 2)]
        behind = turn(behind, (ax * left[1] + ay * left[2] > ax * right[1] + ay * right[2]) and -2 or 2)
    end
    local spot = openPoint(map, record, place, behind, 42, AHEAD)
    if spot then
        walk(record, h, spot, tick)
        pace(record, true)
    else
        resume(h, tick, 900)
    end
end

-- around a commander; attacks the same place from another side
function phases.escort(map, record, h, tick)
    local boss = companion(map, h.boss)
    -- on its way to the gap it has found: stay posted until it strikes
    local going = boss and boss.hunt and boss.hunt.phase == "sneak"
    if not boss or not (boss.commanding or going or boss.state == "attack") then
        return resume(h, tick)
    end
    local side = (h.slot % 2 == 1) and 2 or -2
    if boss.state == "attack" then
        if not h.front then
            local target, from = boss.target, boss.entity.position
            h.front = {x = target.x, y = target.y}
            local sector = turn(sectorOf(from.x - target.x, from.y - target.y), side)
            local spot = openPoint(map, record, h.front, sector, 90, AHEAD)
            if spot then
                walk(record, h, spot, tick)
                pace(record, true)
                return
            end
        elseif h.goal and not arrived(record, h, tick) then
            return
        end
        return strike(map, record, tick, h.front)
    end
    if h.goal then
        if arrived(record, h, tick) then
            h.goal = nil
            stand(record, 7200, boss.target)
        end
    elseif not h.posted then
        h.posted = true
        local from, target = boss.entity.position, boss.target
        local sector = turn(sectorOf(target.x - from.x, target.y - from.y), side * (h.slot > 2 and 1.5 or 1))
        local spot = openPoint(map, record, from, sector, 18, AWAY)
        if spot then
            walk(record, h, spot, tick)
        end
    elseif not busy(record) then
        stand(record, 7200, boss.target)
    end
end

function phases.command(map, record, h, tick)
    if h.battleTick then
        -- the defenders are busy now
        if tick >= h.battleTick + 480 then
            if h.front then
                strike(map, record, tick, h.front)
            else
                record.commanding = nil
                assault(map, record, h, tick)
            end
        end
        return
    end
    if notice(map, record, h, tick) then
        record.commanding = nil
        return
    end
    if h.flinch then
        -- something reaches it here: another place
        h.flinch, record.commanding, h.side = nil, nil, -h.side
        return resume(h, tick)
    end
    local position = record.entity.position
    local front = operations.battle(map, position, 320, tick)
    if not front and squadsAround(map, record.target, 2, fighting) then
        front = record.target
    end
    if front then
        h.battleTick, h.front = tick, {x = front.x, y = front.y}
        voice(map, record, "call", tick)
    elseif packNear(map, position) then
        h.battleTick, h.front = tick, nil       -- its own pack has come: after it, at the best place seen
        voice(map, record, "call", tick)
    elseif tick >= h.musterUntil then
        assault(map, record, h, tick)
    elseif not busy(record) then
        stand(record, 7200, record.target)
    end
end

function phases.challenge(map, record, h, tick)
    if notice(map, record, h, tick) then
        record.duel = true
        map.duelTruce = tick + 900
        return
    end
    if tick >= h.challengeUntil then
        if h.challenges >= 2 then
            return assault(map, record, h, tick)
        end
        resume(h, tick)
    elseif not busy(record) then
        local body = playerNear(map, record.entity.position, 200)
        stand(record, 600, body and body.position or record.target)
    end
end

function phases.rally(map, record, h, tick)
    if h.goal then
        if not arrived(record, h, tick) then
            return
        end
        h.goal = nil
        stand(record, RALLY_TICKS, record.target)
    end
    if (not h.packTick) and packNear(map, record.entity.position) then
        h.packTick = tick
    end
    if tick >= h.rallyUntil or (h.packTick and tick >= h.packTick + 240) then
        assault(map, record, h, tick)
    end
end

----------------------------------------------------------------------------------------------------------------------
-- interface for libs/Champions.lua

-- unitName: the ordinary prototype, its faction leans towards a character
function hunt.born(record, unitName)
    local traits = TRAITS[record.kind] or TRAITS.champion
    local faction = record.kind == "champion" and unitName and unitName:match("^(.+)%-%a+%-v%d+%-t%d+%-rampant$")
    local leaning = faction and LEANING[faction]
    if leaning and mRandom(2) == 1 then
        record.trait = leaning
    else
        record.trait = traits[mRandom(#traits)]
    end
end

-- the avenger of a super-hive knows who destroyed it
function hunt.avenge(record, cause)
    record.trait = "avenger"
    if cause and cause.valid then
        local player = playerOf(cause)
        record.grudge = {entity = cause, weight = 0, player = player and player.index or nil}
    end
end

-- false: no hunt now (classic behaviour, the last stand, already under the guns), attack as before
function hunt.begin(map, record, tick)
    if record.lastStand or not aiBrain.active(map.universe) then
        return false
    end
    local position = record.entity.position
    if guns(map, position.x, position.y, 2) > 0 then
        return false
    end
    if not record.trait then
        hunt.born(record)
    end
    -- every new hunt goes round the other way
    record.side = record.side and -record.side or (mRandom(2) == 1 and 1 or -1)
    record.target = pickTarget(map) or record.target
    record.commanding, record.duel = nil, nil
    record.state, record.stateTick = "hunt", tick
    local h = {phase = "roam", side = record.side, untilTick = tick + APPROACH_TICKS, steps = 0, blocked = 0,
               trail = {}, probes = {}, gaps = {}, path = {}, safe = {x = position.x, y = position.y}}
    if record.trait == "duelist" then
        local body = playerNear(map, position, 700)
        if body then
            local place = body.position
            h.focus = {x = place.x, y = place.y}
        end
    end
    record.hunt = h
    return true
end

-- the next building while it is already inside the base
function hunt.nearby(map, record)
    if not aiBrain.active(map.universe) then
        return nil
    end
    local entity = nearestOf(map, record.entity.position, 48, VICTIMS, 32)
    if entity then
        local position = entity.position
        return {x = position.x, y = position.y}
    end
end

function hunt.step(map, record, tick)
    local h = record.hunt
    if not (h and h.gaps and phases[h.phase]) then
        -- a hunt saved by an earlier version starts anew
        if not hunt.begin(map, record, tick) then
            strike(map, record, tick)
        end
        return
    end
    local position = record.entity.position
    if record.lastStand then
        return strike(map, record, tick, position, (playerNear(map, position, 80)))
    end
    if h.insulted then
        h.insulted = nil
        if h.phase ~= "rally" then
            record.duel, map.duelTruce = nil, nil
            announce(map, record, "Insult")
            return startRally(map, record, h, tick)
        end
    end
    local foe = h.provoked
    if foe then
        h.provoked = nil
        if foe.valid and foe.surface == map.surface and h.phase ~= "pounce"
            and distance2(foe.position, position) <= 70 * 70 and exposed(map, foe) then
            record.commanding = nil
            if h.phase == "challenge" then
                record.duel = true
            end
            pounce(map, record, h, foe, tick)
            return
        end
    end
    if record.trait ~= "commander" and record.trait ~= "duelist" and tick >= (h.listen or 0) then
        -- it hears an assault of the colony: the guns look there, so it strikes elsewhere
        h.listen = tick + 300
        local front = operations.battle(map, position, 320, tick)
        if front and h.started and not h.cover then
            h.untilTick = mMin(h.untilTick, tick + 2400)
        end
        h.cover = front
    end
    phases[h.phase](map, record, h, tick)
end

-- every hit. Only notes here, orders are given in the next step
function hunt.hurt(map, record, event, damage)
    local cause = event.cause
    local hostile = map.universe.activePlayerForceSet
    if not (cause and cause.valid and hostile and hostile[cause.force.name]) then
        cause = nil
    end
    if cause and record.trait == "avenger" then
        -- the one that did most of the damage lately
        local suspect = record.suspect
        if suspect and suspect.entity == cause then
            suspect.weight = suspect.weight + damage
        elseif suspect and suspect.weight > damage then
            suspect.weight = suspect.weight - damage
        else
            local player = playerOf(cause)
            record.suspect = {entity = cause, weight = damage, player = player and player.index or nil}
        end
    end
    local h = record.hunt
    -- A gun ends the duel at once, also in a retreat or a last stand: this very
    -- hit can drop the hunt before its next step.
    local foul = record.duel and cause and not MOBILE[cause.type]
    if foul then
        record.duel, map.duelTruce = nil, nil
    end
    if record.state ~= "hunt" or not h then
        return
    end
    h.rest = 0      -- does not stand still under fire
    if h.phase == "command" then
        h.flinch = true
    end
    if not cause then
        return
    end
    local mobile = MOBILE[cause.type]
    local tick = event.tick
    if record.trait == "watcher" then
        if mobile and tick >= (h.shyTick or 0) then
            h.shyTick, h.shy = tick + 120, mMin(32, (h.shy or 0) + 8)
        end
    elseif (h.phase == "challenge" and ((not mobile) or distance2(cause.position, record.entity.position) > 50 * 50))
        or (foul and h.phase == "pounce") then
        h.insulted = true
    elseif mobile and record.trait ~= "feigner" then
        h.provoked = cause
    end
end

-- heavily wounded and about to retreat: remember where and by whom
function hunt.beaten(map, record, tick)
    local position = record.entity.position
    record.wounds = (record.wounds or 0) + 1
    record.scars = record.scars or {}
    record.scars[#record.scars + 1] = {x = position.x, y = position.y}
    if #record.scars > 4 then
        table.remove(record.scars, 1)
    end
    if record.suspect then
        record.grudge, record.suspect = record.suspect, nil
    end
    record.hunt, record.commanding = nil, nil
    pace(record, false)
    if aiBrain.active(map.universe) then
        voice(map, record, "wound", tick)
    end
end

-- an hour boss runs only once
function hunt.defiant(map, record)
    if record.kind ~= "hourBoss" or (record.wounds or 0) < 1 or not aiBrain.active(map.universe) then
        return false
    end
    record.lastStand = true
    announce(map, record, "Last")
    return true
end

-- a duel won by a player in person: revenge squads and ordinary waves rest for a while
function hunt.fallen(map, record, event)
    local cause = event.cause
    if not (map and record.duel) then
        return
    end
    record.duel, map.duelTruce = nil, nil
    if cause and cause.valid and MOBILE[cause.type] then
        local tick = event.tick
        map.duelTruce = tick + TRUCE_TICKS
        -- Kept apart from the duel itself, which another champion can start or spoil,
        -- and from the pause between waves, which only some states of the AI know.
        map.duelRest = tick + TRUCE_TICKS
        announce(map, record, "Won")
    end
end

-- the record of a champion, shown under its name
function hunt.deed(record, victimType)
    if victimType == "wall" then
        return
    end
    local deeds = record.deeds or {buildings = 0, players = 0}
    record.deeds = deeds
    if victimType == "character" then
        deeds.players = deeds.players + 1
    elseif not MOBILE[victimType] then
        deeds.buildings = deeds.buildings + 1
    end
    local text = {"rampant-champion-deeds.tally", deeds.buildings, deeds.players}
    if record.tally and record.tally.valid then
        record.tally.text = text
        return
    end
    local entity = record.entity
    record.tally = rendering.draw_text({
        text = text,
        surface = entity.surface,
        target = {entity = entity, offset = {0, entity.prototype.selection_box.left_top.y + 0.1}},
        color = {r = 0.85, g = 0.75, b = 0.6, a = 1},
        scale = 0.8,
        alignment = "center",
        vertical_alignment = "middle",
    })
end

return hunt
