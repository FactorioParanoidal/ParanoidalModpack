if chunkUtilsG then
    return chunkUtilsG
end
local chunkUtils = {}

-- imports

local baseUtils = require("legacy/libs/BaseUtils")
local constants = require("legacy/libs/Constants")
local mapUtils = require("legacy/libs/MapUtils")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
local aiBrain = require("legacy/libs/AIBrain")
local foreignEnemies = require("legacy/libs/ForeignEnemies")

-- constants

local HIVE_BUILDINGS_TYPES = constants.HIVE_BUILDINGS_TYPES

local DEFINES_WIRE_TYPE_RED = defines.wire_type.red
local DEFINES_WIRE_TYPE_GREEN = defines.wire_type.green

local CHUNK_PASS_THRESHOLD = constants.CHUNK_PASS_THRESHOLD

local AI_STATE_ONSLAUGHT = constants.AI_STATE_ONSLAUGHT

local BASE_PHEROMONE = constants.BASE_PHEROMONE
local PLAYER_PHEROMONE = constants.PLAYER_PHEROMONE
local RESOURCE_PHEROMONE = constants.RESOURCE_PHEROMONE
local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local GENERATOR_PHEROMONE_LEVEL = constants.GENERATOR_PHEROMONE_LEVEL

local GET_ENTITY_PHEROMONES = constants.GET_ENTITY_PHEROMONES
local BUILDING_PHEROMONES = constants.BUILDING_PHEROMONES
local isFactorissimoName = constants.isFactorissimoName
local FACTORISSIMO_ENTITY_FEROMONE = constants.FACTORISSIMO_ENTITY_FEROMONE


local CHUNK_SIZE = constants.CHUNK_SIZE
local CHUNK_SIZE_DIVIDER = constants.CHUNK_SIZE_DIVIDER

local CHUNK_NORTH_SOUTH = constants.CHUNK_NORTH_SOUTH
local CHUNK_EAST_WEST = constants.CHUNK_EAST_WEST

local CHUNK_ALL_DIRECTIONS = constants.CHUNK_ALL_DIRECTIONS
local CHUNK_IMPASSABLE = constants.CHUNK_IMPASSABLE

local RESOURCE_NORMALIZER = constants.RESOURCE_NORMALIZER

local CHUNK_TICK = constants.CHUNK_TICK
local GLOBAL_LVLUP_COOLDOWN = constants.GLOBAL_LVLUP_COOLDOWN

local MAXIMUM_BASE_RADIUS = constants.MAXIMUM_BASE_RADIUS
local BASE_CHANGING_CHANCE = constants.BASE_CHANGING_CHANCE

local VANILLA_ENTITIES = constants.VANILLA_ENTITIES


-- imported functions

local setNestCount = chunkPropertyUtils.setNestCount
local setPlayerBaseGenerator = chunkPropertyUtils.setPlayerBaseGenerator
local addPlayerBaseGenerator = chunkPropertyUtils.addPlayerBaseGenerator


local setResourceGenerator = chunkPropertyUtils.setResourceGenerator
local addResourceGenerator = chunkPropertyUtils.addResourceGenerator
local setPlayerTurretCount = chunkPropertyUtils.setPlayerTurretCount
local setHiveCount = chunkPropertyUtils.setHiveCount
local setTrapCount = chunkPropertyUtils.setTrapCount
local setTurretCount = chunkPropertyUtils.setTurretCount
local setUtilityCount = chunkPropertyUtils.setUtilityCount
local getPlayerBaseGenerator = chunkPropertyUtils.getPlayerBaseGenerator
local getNestCount = chunkPropertyUtils.getNestCount
local getHiveCount = chunkPropertyUtils.getHiveCount
local getTrapCount = chunkPropertyUtils.getTrapCount
local getUtilityCount = chunkPropertyUtils.getUtilityCount
local getTurretCount = chunkPropertyUtils.getTurretCount
local setRaidNestActiveness = chunkPropertyUtils.setRaidNestActiveness
local setNestActiveness = chunkPropertyUtils.setNestActiveness

local processNestActiveness = chunkPropertyUtils.processNestActiveness

local getEnemyStructureCount = chunkPropertyUtils.getEnemyStructureCount

local evoToTier = baseUtils.evoToTier
local findNearbyBase = baseUtils.findNearbyBase
local createBase = baseUtils.createBase
local upgradeEntity = baseUtils.upgradeEntity

local changeEntityAligment = baseUtils.changeEntityAligment
local changeEntityLvl = baseUtils.changeEntityLvl
local getDynamicRates = baseUtils.getDynamicRates
local changeEntityAndUpdateDynamicRates = baseUtils.changeEntityAndUpdateDynamicRates

local thisIsNewEnemyPosition = chunkPropertyUtils.thisIsNewEnemyPosition

local getChunkBase = chunkPropertyUtils.getChunkBase
local setChunkBase = chunkPropertyUtils.setChunkBase
local removeChunkBase = chunkPropertyUtils.removeChunkBase
local setPassable = chunkPropertyUtils.setPassable
local setPathRating = chunkPropertyUtils.setPathRating

local getChunkByXY = mapUtils.getChunkByXY

local mMin = math.min
local mMax = math.max
local mFloor = math.floor
local mRandom = math.random

-- module code

-- Prototype data is constant during a session: cache by entity name (not saved, identical on every peer).
local overlapBoundingBoxes = {}

local function getEntityOverlapChunks(map, entity)
    local entityName = entity.name
    local boundingBox = overlapBoundingBoxes[entityName]
    if boundingBox == nil then
        local prototype = entity.prototype
        boundingBox = prototype.collision_box or prototype.selection_box or false
        overlapBoundingBoxes[entityName] = boundingBox
    end
    local overlapArray = map.universe.chunkOverlapArray

    overlapArray[1] = -1 --LeftTop
    overlapArray[2] = -1 --RightTop
    overlapArray[3] = -1 --LeftBottom
    overlapArray[4] = -1 --RightBottom

    if boundingBox then
        local center = entity.position
        local topXOffset
        local topYOffset

        local bottomXOffset
        local bottomYOffset

        topXOffset = boundingBox.left_top.x
        topYOffset = boundingBox.left_top.y
        bottomXOffset = boundingBox.right_bottom.x
        bottomYOffset = boundingBox.right_bottom.y

        local leftTopChunkX = mFloor((center.x + topXOffset) * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE
        local leftTopChunkY = mFloor((center.y + topYOffset) * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE

        local rightTopChunkX = mFloor((center.x + bottomXOffset) * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE
        local leftBottomChunkY = mFloor((center.y + bottomYOffset) * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE

        overlapArray[1] = getChunkByXY(map, leftTopChunkX, leftTopChunkY) -- LeftTop
        if (leftTopChunkX ~= rightTopChunkX) then
            overlapArray[2] = getChunkByXY(map, rightTopChunkX, leftTopChunkY) -- RightTop
        end
        if (leftTopChunkY ~= leftBottomChunkY) then
            overlapArray[3] = getChunkByXY(map, leftTopChunkX, leftBottomChunkY) -- LeftBottom
        end
        if (leftTopChunkX ~= rightTopChunkX) and (leftTopChunkY ~= leftBottomChunkY) then
            overlapArray[4] = getChunkByXY(map, rightTopChunkX, leftBottomChunkY) -- RightBottom
        end
    end
    return overlapArray
end

local function scanPaths(chunk, map, blockingTiles)
    local surface = map.surface
    local pass = CHUNK_IMPASSABLE

    local x, y = chunk.x, chunk.y
    local right, bottom = x + CHUNK_SIZE, y + CHUNK_SIZE

    local universe = map.universe
    local filteredEntitiesCliffQuery = universe.filteredEntitiesCliffQuery
    local filteredTilesPathQuery = universe.filteredTilesPathQuery
    local clearInside = false
    if blockingTiles == 0 then
        -- Both tile queries use the same collision mask. An empty full-chunk
        -- result also proves every interior strip clear, but not the outer strip.
        local area = universe.filteredTilesQuery.area
        clearInside = area[1][1] == x and area[1][2] == y and area[2][1] == right and area[2][2] == bottom
            and universe.filteredTilesQuery.collision_mask == filteredTilesPathQuery.collision_mask
    end
    local count_entities_filtered = surface.count_entities_filtered
    local count_tiles_filtered = surface.count_tiles_filtered

    local passableNorthSouth = false
    local passableEastWest = false

    local topPosition = filteredEntitiesCliffQuery.area[1]
    local bottomPosition = filteredEntitiesCliffQuery.area[2]
    topPosition[2] = y
    bottomPosition[2] = bottom

    -- Retain one actually clear interior strip per axis. Prefer the centre;
    -- still test every original strip, including the outer fallback, for the ordinary pass flag.
    local col, row = false, false
    for i = 0, CHUNK_SIZE do
        local xi = x + (i == 0 and 16 or i <= 16 and i-1 or i)
        topPosition[1] = xi
        bottomPosition[1] = xi + 1
        if (count_entities_filtered(filteredEntitiesCliffQuery) == 0) and
            ((clearInside and xi < right) or count_tiles_filtered(filteredTilesPathQuery) == 0)
        then
            passableNorthSouth = true
            if xi < right then col = xi-x end
            break
        end
    end

    topPosition[1] = x
    bottomPosition[1] = right

    for i = 0, CHUNK_SIZE do
        local yi = y + (i == 0 and 16 or i <= 16 and i-1 or i)
        topPosition[2] = yi
        bottomPosition[2] = yi + 1
        if (count_entities_filtered(filteredEntitiesCliffQuery) == 0) and
            ((clearInside and yi < bottom) or count_tiles_filtered(filteredTilesPathQuery) == 0)
        then
            passableEastWest = true
            if yi < bottom then row = yi-y end
            break
        end
    end

    if passableEastWest and passableNorthSouth then
        pass = CHUNK_ALL_DIRECTIONS
    elseif passableEastWest then
        pass = CHUNK_EAST_WEST
    elseif passableNorthSouth then
        pass = CHUNK_NORTH_SOUTH
    end
    chunk.colonyCol,chunk.colonyRow = col,row
    chunk.terrainPass = pass -- not the later fallback for a chunk with structures
    return pass
end

-- The filters depend on loaded prototypes and on the current player-structure query.
-- Keep the cache local so older saves also get it on their first scan after loading.
local factorissimoNames, factorissimoQuery, playerStructureQuery
local function getFactorissimoQuery(query)
    if not factorissimoNames then
        factorissimoNames = {}
        for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = "storage-tank"}})) do
            if isFactorissimoName(name) then factorissimoNames[#factorissimoNames + 1] = name end
        end
    end
    if #factorissimoNames == 0 then return end
    if playerStructureQuery ~= query then
        playerStructureQuery = query
        factorissimoQuery = {area = query.area, force = query.force, collision_mask = "player",
            type = "storage-tank", name = factorissimoNames}
    end
    return factorissimoQuery
end

local reserveLevels = {}
for _,kind in ipairs(aiBrain.field.reserveKinds) do reserveLevels[constants.BUILDING_PHEROMONES[kind]]=true end

-- Only an unrestricted absence in the same area and forces can rule out
-- infrastructure. A missing, narrower or unfamiliar query proves nothing.
local function emptyForHeavy(u,q)
    if q.area~=u.area or q.force~=u.activePlayerForces or q.limit~=1 then return end
    for key in pairs(q) do if key~='area' and key~='force' and key~='limit' then return end end
    return true
end

local function scorePlayerBuildings(map, chunk)
    local surface = map.surface
    local universe = map.universe
    local turretsCount = 0
    local baseScent, detectionScent = 0, 0
    local sample, empty
    local possible = 0
    local present = false
    local forces = universe.activePlayerForces
    if forces and forces[1] then
        local query = universe.hasPlayerStructuresQuery
        if aiBrain.active(universe) then
            -- Reuse the same limit=1 presence search to observe an old
            -- building. One engine call, no new sweep over existing maps.
            sample = surface.find_entities_filtered(query)[1]
            present = sample ~= nil
        else
            present = surface.count_entities_filtered(query) > 0
        end
        if not present and universe.heavyAI and not universe.classicAI then empty=emptyForHeavy(universe,query) end
    end
    if present then
        for lvlName, values in pairs(GENERATOR_PHEROMONE_LEVEL) do
            local query = universe.filteredEntities_player_pheromones[lvlName]
            if query then
                local enityCnt = surface.count_entities_filtered(query)
                if universe.colonyMind and reserveLevels[lvlName] then possible=possible+enityCnt end
                local query2 = universe.ignoredEntities_player_pheromones[lvlName]
                if query2 then
                    enityCnt = mMax(enityCnt - surface.count_entities_filtered(query2), 0)
                end

                baseScent = baseScent + enityCnt*values[BASE_PHEROMONE]
                detectionScent = detectionScent + enityCnt*values[BASE_DETECTION_PHEROMONE]
                if lvlName == "turrets" then
                    turretsCount = turretsCount + enityCnt
                end
            end
        end

        local query = getFactorissimoQuery(universe.hasPlayerStructuresQuery)
        if query then
            local count = surface.count_entities_filtered(query)
            baseScent = baseScent + count * FACTORISSIMO_ENTITY_FEROMONE[BASE_PHEROMONE]
            detectionScent = detectionScent + count * FACTORISSIMO_ENTITY_FEROMONE[BASE_DETECTION_PHEROMONE]
        end
    end
    setPlayerBaseGenerator(map, chunk, baseScent, BASE_PHEROMONE)
    setPlayerBaseGenerator(map, chunk, detectionScent, BASE_DETECTION_PHEROMONE)
    setPlayerTurretCount(map, chunk, turretsCount)
    -- weak spots, strongpoints and infrastructure for the AI tactics (universe.area still holds this chunk)
    aiBrain.onPlayerChunkScored(map, chunk, baseScent, turretsCount, empty)
    if sample and turretsCount <= 2 and baseScent > 0 then
        aiBrain.field.observe(map, sample)
        if universe.colonyMind then aiBrain.field.sampleChunk(map,chunk,sample,possible) end
    end

    return baseScent
end

-- Big Monsters / mferrari structures are never replaced (libs/ForeignEnemies.lua)
local isForeign = foreignEnemies.isForeign
function chunkUtils.needReplacement(map, entity)
    local needReplacement = false
    if isForeign(entity.name) then
        return false
    end
    if not VANILLA_ENTITIES[entity.name] then
        if not map.replaceModedNests then
            needReplacement = false
        else
            needReplacement = ((not map.universe.ALLOW_OTHER_ENEMIES) and (mRandom()<0.4))
        end
    else
        needReplacement = true
    end

    return needReplacement
end

local needReplacement = chunkUtils.needReplacement

local neutral_source, bounded_neutral
local function neutral_path_rating(surface, universe)
    local query = universe.filteredEntitiesChunkNeutral
    -- Upgrade replaces the whole filter; its area coordinates change in place. Keep that live
    -- area and any legacy fields, but never write our saturation limit into saved state.
    if query.limit == nil then
        if neutral_source ~= query then
            bounded_neutral = {limit = 200}
            for k, v in pairs(query) do bounded_neutral[k] = v end
            neutral_source = query
        end
        query = bounded_neutral
    end
    return mMax(0, mMin(1 - surface.count_entities_filtered(query) * 0.005, 1) * 0.20)
end

function chunkUtils.initialScan(chunk, map, tick)
    local surface = map.surface
    local universe = map.universe
    local blockingTiles = surface.count_tiles_filtered(universe.filteredTilesQuery)
    local waterTiles = (1 - blockingTiles * 0.0009765625) * 0.80
    local enemyBuildings = surface.find_entities_filtered(universe.filteredEntitiesEnemyStructureQuery)

    if (waterTiles >= CHUNK_PASS_THRESHOLD) or (#enemyBuildings > 0) then
        local neutralObjects = neutral_path_rating(surface, universe)
        local pass = scanPaths(chunk, map, blockingTiles)

        local pheromones = scorePlayerBuildings(map, chunk)

        if ((pheromones > 0) or (#enemyBuildings > 0)) and (pass == CHUNK_IMPASSABLE) then
            pass = CHUNK_ALL_DIRECTIONS
        end

        if (pass ~= CHUNK_IMPASSABLE) then
            local resources = surface.count_entities_filtered(universe.countResourcesQuery) * RESOURCE_NORMALIZER

            local buildingHiveTypeLookup = universe.buildingHiveTypeLookup
            local counts = map.chunkScanCounts
            for i=1,#HIVE_BUILDINGS_TYPES do
                counts[HIVE_BUILDINGS_TYPES[i]] = 0
            end
            local unknownNests = 0
            if (#enemyBuildings > 0) then
                local thisIsRampantEnemy = false
                local base
                if universe.NEW_ENEMIES then
                    base = findNearbyBase(map, chunk, MAXIMUM_BASE_RADIUS, BASE_CHANGING_CHANCE)
                    if base then
                        setChunkBase(map, chunk, base)
                    else
                        base = createBase(map, chunk, tick, (map.hasNonmoddedBiters and thisIsNewEnemyPosition(universe, chunk.x, chunk.y)))
                    end
                    thisIsRampantEnemy = base.thisIsRampantEnemy
                end

                for i = 1, #enemyBuildings do
                    local building = enemyBuildings[i]
                    if building.valid and map.hasNonmoddedBiters and thisIsRampantEnemy
                            and not buildingHiveTypeLookup[building.name] and needReplacement(map, building) then
                        -- The first scan may be a re-index of a populated surface. Keep its live units.
                        building = upgradeEntity(building, base.alignment, map, nil, true, false, true) or building
                    end
                    if building.valid then
                        local hiveType = buildingHiveTypeLookup[building.name] or (building.type == "turret" and "turret")
                        if hiveType then
                            counts[hiveType] = counts[hiveType] + 1
                        elseif building.type == "unit-spawner" and not isForeign(building.name) then
                            unknownNests = unknownNests + 1
                        end
                    end
                end
                setNestCount(map, chunk, counts["spitter-spawner"] + counts["biter-spawner"] + counts["super-hive"] + unknownNests)
                setUtilityCount(map, chunk, counts["utility"])
                setHiveCount(map, chunk, counts["hive"])
                setTrapCount(map, chunk, counts["trap"])
                setTurretCount(map, chunk, counts["turret"])
                if map.suspended then
                    map.suspended = false
                    map.suspendCheckTick = tick
                end
            end

            setResourceGenerator(map, chunk, resources)

            setPassable(map, chunk, pass)
            setPathRating(map, chunk, waterTiles + neutralObjects)

            return chunk
        end
    end

    return -1
end

function chunkUtils.chunkPassScan(chunk, map)
    local surface = map.surface
    local universe = map.universe
    local blockingTiles = surface.count_tiles_filtered(universe.filteredTilesQuery)
    local waterTiles = (1 - blockingTiles * 0.0009765625) * 0.80

    if (waterTiles >= CHUNK_PASS_THRESHOLD) then
        local neutralObjects = neutral_path_rating(surface, universe)
        local pass = scanPaths(chunk, map, blockingTiles)

        local playerObjects = getPlayerBaseGenerator(map, chunk, BASE_PHEROMONE)

        local nests = getNestCount(map, chunk)

        if ((playerObjects > 0) or (nests > 0)) and (pass == CHUNK_IMPASSABLE) then
            pass = CHUNK_ALL_DIRECTIONS
        end

        setPassable(map, chunk, pass)
        chunk.passRevision = (chunk.passRevision or 0) + 1
        setPathRating(map, chunk, waterTiles + neutralObjects)

        return chunk
    end

    return -1
end

function chunkUtils.mapScanPlayerChunk(chunk, map)
    scorePlayerBuildings(map, chunk)
end

function chunkUtils.mapScanResourceChunk(chunk, map)
    local surface = map.surface
    local universe = map.universe
    local resources = surface.count_entities_filtered(universe.countResourcesQuery) * RESOURCE_NORMALIZER
    setResourceGenerator(map, chunk, resources)
    local waterTiles = (1 - (surface.count_tiles_filtered(universe.filteredTilesQuery) * 0.0009765625)) * 0.80
    setPathRating(map, chunk, waterTiles + neutral_path_rating(surface, universe))
end

function chunkUtils.mapScanEnemyChunk(chunk, map)
    local universe = map.universe
    local buildingHiveTypeLookup = universe.buildingHiveTypeLookup
    local buildings = map.surface.find_entities_filtered(universe.filteredEntitiesEnemyStructureQuery)
    local counts = map.chunkScanCounts

    local FactionCounts = {}
    local enemyAlignmentLookup = universe.enemyAlignmentLookup
    local base = getChunkBase(map, chunk)
    local changingEntities = false

    local buildingsLvl = 1

    local thisIsRampantEnemy = false
    if universe.NEW_ENEMIES and base and base.thisIsRampantEnemy then
        thisIsRampantEnemy = true
        changingEntities = base.changingEntities

        buildingsLvl = mMax(map.buildingsLvl - mRandom(0, 2), 1)
    end


    for i=1,#HIVE_BUILDINGS_TYPES do
        counts[HIVE_BUILDINGS_TYPES[i]] = 0
    end

    local mutatesCnt = 0
    local maxMutations = 5
    local tick = game.tick

    local pendingMutations = universe.pendingMutations
    local pendingEntities = pendingMutations["entities"]
    local pendingChunks = pendingMutations["chunks"]
    local pendingEntitiesCnt = 0
    local chunkIndex = "x"..chunk.x.."y"..chunk.y.."m"..map.surface.index

    local buildingsCnt = 0	-- own structures and foreign worms; foreign spawners are left out

    for i=1,#buildings do
        local building = buildings[i]
        local newBuilding
        local foreignSpawner = (building.type == "unit-spawner") and isForeign(building.name)
        -- mutation and upgrade--
        if thisIsRampantEnemy and (not pendingChunks[chunkIndex]) and building.valid and not foreignSpawner then
            if changingEntities then
                -- only structures a mutation can change (changeEntityAndUpdateDynamicRates): a faction of this mod
                if ((chunk.nextMutationTick  or 0) < tick) and buildingHiveTypeLookup[building.name] and enemyAlignmentLookup[building.name] then
                    -- if mutatesCnt>maxMutations then
                        pendingEntitiesCnt = pendingEntitiesCnt + 1
                        local entityData = {
                            ["chunkIndex"] = chunkIndex,
                            ["surfaceIndex"] = map.surface.index,
                            ["chunk"] = chunk,
                            ["base"] = base,
                            ["entity"] = building
                        }
                        pendingEntities[building.unit_number] = entityData
                    -- else
                        -- if newBuilding then
                            -- mutatesCnt = mutatesCnt + 1
                            -- building = newBuilding
                        -- end
                    -- end
                end
            else
                local oldLvl = universe.buildingTierLookup[building.name]
                if oldLvl and (oldLvl<buildingsLvl) and (universe.lvlupTick<=tick) then
                    --local oldName = building.name
                    newBuilding = changeEntityLvl(building, buildingsLvl, map)
                    if newBuilding then
                        universe.lvlupTick = tick + GLOBAL_LVLUP_COOLDOWN
                        building = newBuilding
                    end
                end
            end
        end

        -----
        if building.valid and not foreignSpawner then
            buildingsCnt = buildingsCnt + 1
            local hiveType = buildingHiveTypeLookup[building.name] or
                (((building.type == "turret") and "turret")
                    or ((building.type =="unit-spawner") and "biter-spawner")
                )
            counts[hiveType] = counts[hiveType] + 1

            if universe.NEW_ENEMIES then
                if building.type =="unit-spawner" then
                    local faction = enemyAlignmentLookup[building.name]
                    if faction then
                        FactionCounts[faction] = (FactionCounts[faction] or 0) + 1
                    end
                end
            end
        end
    end

    if pendingEntitiesCnt > 0 then
        pendingChunks[chunkIndex] = pendingEntitiesCnt
    end

    if (mutatesCnt > 0) or (pendingEntitiesCnt > 0) then
        chunk.nextMutationTick = tick + mMin(pendingEntitiesCnt + mutatesCnt, 20)*1800
    end


    if universe.NEW_ENEMIES then
        if (buildingsCnt > 0) and not base then
            base = findNearbyBase(map, chunk, MAXIMUM_BASE_RADIUS, BASE_CHANGING_CHANCE)
            if base then
                setChunkBase(map, chunk, base)
            else
                local FactionCountsIterator = next(FactionCounts, nil)
                if FactionCountsIterator then
                    base = createBase(map, chunk, game.tick, true)
                else
                    base = createBase(map, chunk, game.tick, thisIsNewEnemyPosition(universe, chunk.x, chunk.y))
                end
                setChunkBase(map, chunk, base)
            end
            thisIsRampantEnemy = base.thisIsRampantEnemy
        ----------------
        end
        if (buildingsCnt == 0) and base then
            removeChunkBase(map, chunk, base)
        end
    end


    setNestCount(map, chunk, counts["spitter-spawner"] + counts["biter-spawner"] + counts["super-hive"])
    setUtilityCount(map, chunk, counts["utility"])
    setHiveCount(map, chunk, counts["hive"])
    setTrapCount(map, chunk, counts["trap"])
    setTurretCount(map, chunk, counts["turret"])
    if (counts["spitter-spawner"] == 0) and (counts["biter-spawner"] == 0) and (counts["super-hive"] == 0) then
        chunkPropertyUtils.setNestActiveness(map, chunk, 0)
        chunkPropertyUtils.setRaidNestActiveness(map, chunk, 0)
    end

    if universe.NEW_ENEMIES and thisIsRampantEnemy then
        local baseChunkFactions = {}

        if base then
            base.chunkFactions[chunk] = FactionCounts
        end
    end

    if map.suspended and (counts["spitter-spawner"] + counts["biter-spawner"] > 0) then
        map.suspended = false
        map.suspendCheckTick = game.tick
    end
end

function chunkUtils.entityForPassScan(map, entity)
    local overlapArray = getEntityOverlapChunks(map, entity)

    for i=1,#overlapArray do
        local chunk = overlapArray[i]
        if (chunk ~= -1) then
            local chunkData = {chunk.x, chunk.y, map.surface.index, chunk}
            local chunkIndex = "x"..chunkData[1].."y"..chunkData[2].."m"..chunkData[3]
            map.universe.chunkToPassScan[chunkIndex] = chunkData
        end
    end
end

function chunkUtils.createChunk(topX, topY)
    local chunk = {
        x = topX,
        y = topY
    }
    chunk[BASE_PHEROMONE] = 0
    chunk[BASE_DETECTION_PHEROMONE] = 0
    chunk[PLAYER_PHEROMONE] = 0
    chunk[RESOURCE_PHEROMONE] = 0
    chunk[CHUNK_TICK] = 0
    chunk["deathLevel"] = nil
    chunk.nextSquadTick = nil
    return chunk
end

function chunkUtils.colorChunk(chunk, surface, color)
    local lx = math.floor(chunk.x * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE
    local ly = math.floor(chunk.y * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE

    rendering.draw_rectangle({
            color = color or {0.1, 0.3, 0.1, 0.6},
            width = 32 * 32,
            filled = true,
            left_top = {lx, ly},
            right_bottom = {lx+32, ly+32},
            surface = surface,
            time_to_live = 180,
            draw_on_ground = true,
            visible = true
    })
end

function chunkUtils.colorXY(x, y, surface, color)
    local lx = math.floor(x * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE
    local ly = math.floor(y * CHUNK_SIZE_DIVIDER) * CHUNK_SIZE

    rendering.draw_rectangle({
            color = color or {0.1, 0.3, 0.1, 0.6},
            width = 32 * 32,
            filled = true,
            left_top = {lx, ly},
            right_bottom = {lx+32, ly+32},
            surface = surface,
            time_to_live = 180,
            draw_on_ground = true,
            visible = true
    })
end


function chunkUtils.registerEnemyBaseStructure(map, entity, base)
    local entityType = entity.type
    if ((entityType == "unit-spawner") or (entityType == "turret")) and (entity.force.name == "enemy")
        and not ((entityType == "unit-spawner") and isForeign(entity.name)) then
        local overlapArray = getEntityOverlapChunks(map, entity)

        local getFunc
        local setFunc
        local universe = map.universe
        local hiveTypeLookup = universe.buildingHiveTypeLookup
        local hiveType = hiveTypeLookup[entity.name]
        if (hiveType == "spitter-spawner") or (hiveType == "biter-spawner") or (hiveType == "super-hive") then
            map.builtEnemyBuilding = map.builtEnemyBuilding + 1
            getFunc = getNestCount
            setFunc = setNestCount
        elseif (hiveType == "turret") then
            map.builtEnemyBuilding = map.builtEnemyBuilding + 1
            getFunc = getTurretCount
            setFunc = setTurretCount
        elseif (hiveType == "trap") then
            getFunc = getTrapCount
            setFunc = setTrapCount
        elseif (hiveType == "utility") then
            map.builtEnemyBuilding = map.builtEnemyBuilding + 1
            getFunc = getUtilityCount
            setFunc = setUtilityCount
        elseif (hiveType == "hive") then
            map.builtEnemyBuilding = map.builtEnemyBuilding + 1
            getFunc = getHiveCount
            setFunc = setHiveCount
        else
            if (entityType == "turret") then
                map.builtEnemyBuilding = map.builtEnemyBuilding + 1
                getFunc = getTurretCount
                setFunc = setTurretCount
            elseif (entityType == "unit-spawner") then
                map.builtEnemyBuilding = map.builtEnemyBuilding + 1
                getFunc = getNestCount
                setFunc = setNestCount
            end
        end

        for i=1,#overlapArray do
            local chunk = overlapArray[i]
            if (chunk ~= -1) then
                setFunc(map, chunk, getFunc(map, chunk) + 1)
                if base then
                    setChunkBase(map, chunk, base)
                end
                processNestActiveness(map, chunk)
           end
        end
    end

    return entity
end

function chunkUtils.unregisterEnemyBaseStructure(map, entity, damageType)
    local entityType = entity.type
    if ((entityType == "unit-spawner") or (entityType == "turret")) and (entity.force.name == "enemy")
        and not ((entityType == "unit-spawner") and isForeign(entity.name)) then
        local overlapArray = getEntityOverlapChunks(map, entity)
        local getFunc
        local setFunc
        local hiveTypeLookup = map.universe.buildingHiveTypeLookup
        local hiveType = hiveTypeLookup[entity.name]
        if (hiveType == "spitter-spawner") or (hiveType == "biter-spawner") or (hiveType == "super-hive") then
            map.lostEnemyBuilding = map.lostEnemyBuilding + 1
            getFunc = getNestCount
            setFunc = setNestCount
        elseif (hiveType == "turret") then
            map.lostEnemyBuilding = map.lostEnemyBuilding + 1
            getFunc = getTurretCount
            setFunc = setTurretCount
        elseif (hiveType == "trap") then
            getFunc = getTrapCount
            setFunc = setTrapCount
        elseif (hiveType == "utility") then
            map.lostEnemyBuilding = map.lostEnemyBuilding + 1
            getFunc = getUtilityCount
            setFunc = setUtilityCount
        elseif (hiveType == "hive") then
            map.lostEnemyBuilding = map.lostEnemyBuilding + 1
            getFunc = getHiveCount
            setFunc = setHiveCount
        else
            if (entityType == "turret") then
                map.lostEnemyBuilding = map.lostEnemyBuilding + 1
                getFunc = getTurretCount
                setFunc = setTurretCount
            elseif (entityType == "unit-spawner") then
                hiveType = "biter-spawner"
                map.lostEnemyBuilding = map.lostEnemyBuilding + 1
                getFunc = getNestCount
                setFunc = setNestCount
            end
        end

        for i=1,#overlapArray do
            local chunk = overlapArray[i]
            if (chunk ~= -1) then
                local count = getFunc(map, chunk)
                if count then
                    if (count <= 1) then
                        if (hiveType == "spitter-spawner") or (hiveType == "biter-spawner") or (hiveType == "super-hive") then
                            setRaidNestActiveness(map, chunk, 0)
                            setNestActiveness(map, chunk, 0)
                        end
                        setFunc(map, chunk, 0)
                        if (getEnemyStructureCount(map, chunk) == 0) then
                            removeChunkBase(map, chunk)
                        end
                    else
                        setFunc(map, chunk, count - 1)
                    end
                end
            end
        end
    end
end

local function ignoredForce(forceName, universe)
    local forceIgnored = true
    for i = 1, #universe.activePlayerForces do
        if universe.activePlayerForces[i] == forceName then
            forceIgnored = false
            break
        end
    end
    return forceIgnored
end

local pointsToAccount = {BASE_PHEROMONE, BASE_DETECTION_PHEROMONE}
-- GET_ENTITY_PHEROMONES of a valid entity depends only on its prototype name: cache it (not saved).
local entityPheromoneValues = {}

function chunkUtils.accountPlayerEntity(entity, map, addObject, creditNatives)
    local forceName = entity.force.name
    if ignoredForce(forceName, map.universe) then
        return
    end
    local entityName = entity.name
    local pheromoneValues = entityPheromoneValues[entityName]
    if not pheromoneValues then
        pheromoneValues = {}
        for i = 1, #pointsToAccount do
            local pheromoneType = pointsToAccount[i]
            pheromoneValues[pheromoneType] = GET_ENTITY_PHEROMONES(entity, pheromoneType)
        end
        entityPheromoneValues[entityName] = pheromoneValues
    end
    local overlapArray
    for i = 1, #pointsToAccount do
        local pheromoneType = pointsToAccount[i]
        if (forceName ~= "enemy") then
            local universe = map.universe
            local entityValue = pheromoneValues[pheromoneType]
            -- the shared overlap array is not touched inside this loop, so one lookup serves both pheromone types
            if not overlapArray then
                overlapArray = getEntityOverlapChunks(map, entity)
            end
            if not addObject then
                if (creditNatives) and (pheromoneType==BASE_PHEROMONE) then
                    if entity.type ~= "wall" then	-- + !КДА 2021.11
                        map.destroyPlayerBuildings = map.destroyPlayerBuildings + 1
                        if universe.aiDifficulty == "Hard" then
                            -- no points while a biter suppressor works (prevents a mass attack on the base it protects).
                            -- The old test was always false (supressionData exists on every map): no points at all
                            local supression = map.supressionData
                            if not (supression and ((supression.supressionType or 0) >= 1)
                                and ((supression.supressionEndTick or 0) >= game.tick)) then
                                if (map.state == AI_STATE_ONSLAUGHT) then
                                    map.points = map.points + entityValue
                                    if universe.aiPointsPrintGainsToChat then
                                        game.print(map.surface.name .. ": Очки: +" .. math.floor(entityValue) .. ". [Уничтожение сооружения] Всего: " .. string.format("%.2f", map.points))
                                    end
                                else
                                    map.points = map.points + entityValue * 0.12
                                    if universe.aiPointsPrintGainsToChat then
                                        game.print(map.surface.name .. ": Очки: +" .. math.floor(entityValue * 0.12) .. ". [Уничтожение сооружения] Всего: " .. string.format("%.2f", map.points))
                                    end
                                end
                            end
                        end
                    end
                end
                entityValue = -entityValue
            end

            local dirtyChunks = map.playerDirtyChunks
            if not dirtyChunks then
                dirtyChunks = {}
                map.playerDirtyChunks = dirtyChunks
            end
            for i=1,#overlapArray do
                local chunk = overlapArray[i]
                if chunk ~= -1 then
                    addPlayerBaseGenerator(map, chunk, entityValue, pheromoneType)
                    -- scanPlayerMap rescans changed chunks first (turret count, ignored buildings)
                    dirtyChunks[chunk] = true
                end
            end
        end
    end
    return entity
end

function chunkUtils.unregisterResource(entity, map)
    if entity.prototype.infinite_resource then
        return
    end
    local overlapArray = getEntityOverlapChunks(map, entity)

    for i=1,#overlapArray do
        local chunk = overlapArray[i]
        if (chunk ~= -1) then
            addResourceGenerator(map, chunk, -RESOURCE_NORMALIZER)
        end
    end
end

function chunkUtils.registerResource(entity, map)
    local overlapArray = getEntityOverlapChunks(map, entity)

    for i=1,#overlapArray do
        local chunk = overlapArray[i]
        if (chunk ~= -1) then
            addResourceGenerator(map, chunk, RESOURCE_NORMALIZER)
        end
    end
end

function chunkUtils.makeImmortalEntity(surface, entity)
    local repairPosition = entity.position
    local repairName = entity.name
    local repairForce = entity.force
    local repairDirection = entity.direction
    local quality = entity.quality.name
    if not entity.can_be_destroyed() then return false end
    -- Signals/stops/lamps with live programmable state are handled in-place
    -- before death. Never rebuild them with default control behavior.
    if entity.get_control_behavior() then return false end
    local connections = {}
    for id, connector in pairs(entity.get_wire_connectors(false)) do
        local targets = {}
        for _, wire in pairs(connector.real_connections) do
            if wire.target.valid and wire.target.owner ~= entity then
                targets[#targets + 1] = {target = wire.target, origin = wire.origin}
            end
        end
        if #targets > 0 then connections[id] = targets end
    end
    if not entity.destroy() then return false end
    local newEntity = surface.create_entity({position=repairPosition, name=repairName,
        direction=repairDirection, force=repairForce, quality=quality})
    if not (newEntity and newEntity.valid) then return false end
    newEntity.destructible = false
    for id, targets in pairs(connections) do
        local connector = newEntity.get_wire_connector(id, true)
        if connector then
            for i = 1, #targets do
                local wire = targets[i]
                if wire.target.valid then connector.connect_to(wire.target, false, wire.origin) end
            end
        end
    end
    return true
end

chunkUtilsG = chunkUtils
return chunkUtils
