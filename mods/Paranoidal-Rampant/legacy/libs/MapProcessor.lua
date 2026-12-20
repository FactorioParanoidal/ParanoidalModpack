if mapProcessorG then
    return mapProcessorG
end
local mapProcessor = {}

-- imports

local pheromoneUtils = require("legacy/libs/PheromoneUtils")
local aiAttackWave = require("legacy/libs/AIAttackWave")
local aiPredicates = require("legacy/libs/AIPredicates")
local constants = require("legacy/libs/Constants")
local mapUtils = require("legacy/libs/MapUtils")
local chunkQueue = require("legacy/libs/ChunkQueue")
local getQueuedChunk = chunkQueue.get
local playerUtils = require("legacy/libs/PlayerUtils")
local chunkUtils = require("legacy/libs/ChunkUtils")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
local baseUtils = require("legacy/libs/BaseUtils")
local squadCompression = require("legacy/libs/SquadCompression")
local aiBrain = require("legacy/libs/AIBrain")
local foreignEnemies = require("legacy/libs/ForeignEnemies")

-- constants

local DURATION_ACTIVE_NEST_DIVIDER = constants.DURATION_ACTIVE_NEST_DIVIDER
local DURATION_ACTIVE_NEST = constants.DURATION_ACTIVE_NEST

local PROCESS_QUEUE_SIZE = constants.PROCESS_QUEUE_SIZE
local RESOURCE_QUEUE_SIZE = constants.RESOURCE_QUEUE_SIZE
local ENEMY_QUEUE_SIZE = constants.ENEMY_QUEUE_SIZE
local PLAYER_QUEUE_SIZE = constants.PLAYER_QUEUE_SIZE
local PLAYER_BACKGROUND_QUEUE_SIZE = constants.PLAYER_BACKGROUND_QUEUE_SIZE

local CLEANUP_QUEUE_SIZE = constants.CLEANUP_QUEUE_SIZE

local CHUNK_SIZE = constants.CHUNK_SIZE

local PROCESS_PLAYER_BOUND = constants.PROCESS_PLAYER_BOUND
local CHUNK_TICK = constants.CHUNK_TICK

local PROCESS_STATIC_QUEUE_SIZE = constants.PROCESS_STATIC_QUEUE_SIZE

local AI_VENGENCE_SQUAD_COST = constants.AI_VENGENCE_SQUAD_COST
local AI_STATE_AGGRESSIVE = constants.AI_STATE_AGGRESSIVE

local AI_STATE_PEACEFUL = constants.AI_STATE_PEACEFUL
local AI_STATE_MIGRATING = constants.AI_STATE_MIGRATING
local AI_STATE_SIEGE = constants.AI_STATE_SIEGE
local AI_STATE_GROWING = constants.AI_STATE_GROWING

local GROWING_COOLDOWN = constants.GROWING_COOLDOWN

local COOLDOWN_RALLY = constants.COOLDOWN_RALLY
local COOLDOWN_RETREAT = constants.COOLDOWN_RETREAT
local COOLDOWN_HUNT = constants.COOLDOWN_HUNT

local BASE_PROCESS_INTERVAL = constants.BASE_PROCESS_INTERVAL

-- imported functions

local processStaticPheromone = pheromoneUtils.processStaticPheromone
local processPheromone = pheromoneUtils.processPheromone

local getDeathGenerator = chunkPropertyUtils.getDeathGenerator
local processBase = baseUtils.processBase

local processNestActiveness = chunkPropertyUtils.processNestActiveness

local formSquads = aiAttackWave.formSquads
local formVengenceSquad = aiAttackWave.formVengenceSquad
local formSettlers = aiAttackWave.formSettlers
local formResourceSettlers = aiAttackWave.formResourceSettlers

local getChunkByPosition = mapUtils.getChunkByPosition
local getChunkByXY = mapUtils.getChunkByXY

local validPlayer = playerUtils.validPlayer

local mapScanEnemyChunk = chunkUtils.mapScanEnemyChunk
local mapScanPlayerChunk = chunkUtils.mapScanPlayerChunk
local mapScanResourceChunk = chunkUtils.mapScanResourceChunk
local registerEnemyBaseStructure = chunkUtils.registerEnemyBaseStructure

local getNestCount = chunkPropertyUtils.getNestCount
local getEnemyStructureCount = chunkPropertyUtils.getEnemyStructureCount
local getNestActiveness = chunkPropertyUtils.getNestActiveness
local getNestActiveTick = chunkPropertyUtils.getNestActiveTick
local setNestActiveTick = chunkPropertyUtils.setNestActiveTick

local getRaidNestActiveness = chunkPropertyUtils.getRaidNestActiveness
local thisIsNewEnemyPosition = chunkPropertyUtils.thisIsNewEnemyPosition

local squadDecompress = squadCompression.squadDecompress

local canAttack = aiPredicates.canAttack
local canMigrate = aiPredicates.canMigrate

local tableSize = table_size

local mMin = math.min
local mMax = math.max

local next = next
local mRandom = math.random

-- module code

--[[
    processing is not consistant as it depends on the number of chunks that have been generated
    so if we process 400 chunks an iteration and 200 chunks have been generated than these are
    processed 3 times a second and 1200 generated chunks would be processed once a second
    In theory, this might be fine as smaller bases have less surface to attack and need to have
    pheromone dissipate at a faster rate.
--]]
function mapProcessor.processMap(map, tick)
    local index = map.processIndex

    local outgoingWave = map.outgoingScanWave
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    local step
    local endIndex
    if outgoingWave then
        step = 1
        endIndex = mMin(index + PROCESS_QUEUE_SIZE, processQueueLength)
    else
        step = -1
        endIndex = mMax(index - PROCESS_QUEUE_SIZE, 1)
    end

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex,step do
        local chunk = getQueuedChunk(map, x)
        if chunk and (chunk[CHUNK_TICK] ~= tick) then
            chunk[CHUNK_TICK] = tick
            processPheromone(map, chunk)
        end
    end

    if outgoingWave and endIndex == processQueueLength then
        map.outgoingScanWave = false
        map.processIndex = endIndex
    elseif not outgoingWave and endIndex == 1 then
        map.outgoingScanWave = true
        map.processIndex = endIndex
    elseif outgoingWave then
        map.processIndex = endIndex + 1
    else
        map.processIndex = endIndex - 1
    end
end

function mapProcessor.processStaticMap(map)
    local index = map.processStaticIndex

    local outgoingWave = map.outgoingStaticScanWave
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    local step
    local endIndex
    if outgoingWave then
        step = 1
        endIndex = mMin(index + PROCESS_STATIC_QUEUE_SIZE, processQueueLength)
    else
        step = -1
        endIndex = mMax(index - PROCESS_STATIC_QUEUE_SIZE, 1)
    end

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex,step do
        local chunk = getQueuedChunk(map, x)
        if chunk then processStaticPheromone(map, chunk) end
    end

    if outgoingWave and endIndex == processQueueLength then
        map.outgoingStaticScanWave = false
        map.processStaticIndex = endIndex
    elseif not outgoingWave and endIndex == 1 then
        map.outgoingStaticScanWave = true
        map.processStaticIndex = endIndex
    elseif outgoingWave then
        map.processStaticIndex = endIndex + 1
    else
        map.processStaticIndex = endIndex - 1
    end
end

local function queueNestSpawners(map, chunk, tick)
    local processActiveNest = map.universe.processActiveNest
    if not processActiveNest[chunk] then
        if (getNestActiveness(map, chunk) > 0) or (getRaidNestActiveness(map, chunk) > 0) then
            processActiveNest[chunk] = {
                map = map,
                tick = tick + DURATION_ACTIVE_NEST
            }
        end
    end
end


-- Preserve the sign-loop order: the pheromone updates read previously visited chunks,
-- and the first entry of each chunk into the vengeance queue determines its position.
local playerScanOffsets = {}
do
    local both, zero = {-1, 1}, {1}
    -- Every 16 ticks: 1-(1-p)^2 of the former per-8-tick probability.
    local chance = {[0] = 1, [32] = 0.75, [64] = 0.19, [96] = 0.0396, [128] = 0.007984}
    for dx = 0, PROCESS_PLAYER_BOUND, CHUNK_SIZE do
        local xSigns = dx == 0 and zero or both
        for dy = 0, PROCESS_PLAYER_BOUND, CHUNK_SIZE do
            local ySigns = dy == 0 and zero or both
            local threshold = chance[mMax(dx, dy)] or 0.003996
            for xi = 1, #xSigns do
                for yi = 1, #ySigns do
                    playerScanOffsets[#playerScanOffsets + 1] = {dx * xSigns[xi], -dy * ySigns[yi], threshold}
                end
            end
        end
    end
end
--[[
    Localized player radius were processing takes place in realtime, doesn't store state
    between calls.
    vs
    the slower passive version processing the entire map in multiple passes.
--]]
function mapProcessor.processPlayers(players, universe, tick)
    -- put down player pheromone for player hunters
    -- randomize player order to ensure a single player isn't singled out
    -- not looping everyone because the cost is high enough already in multiplayer
    local enemyForce = game.forces["enemy"]
    -- reused table (holds at most one entry per player)
    local chunkToPlayerCount = universe.chunkToPlayerCount
    if chunkToPlayerCount then
        for chunk in pairs(chunkToPlayerCount) do
            chunkToPlayerCount[chunk] = nil
        end
    else
        chunkToPlayerCount = {}
        universe.chunkToPlayerCount = chunkToPlayerCount
    end
    local heavy = aiBrain.heavy and aiBrain.heavyActive(universe) and aiBrain.heavy
    for i=1,#players do
        local player = players[i]
        if validPlayer(player) and enemyForce.is_enemy(player.force) then
            local playerCharacter = player.character
            if playerCharacter then
                local map = universe.maps[playerCharacter.surface.index]
                if map then
                    local chunk = getChunkByPosition(map, playerCharacter.position)
                    if (chunk ~= -1) then
                        chunkToPlayerCount[chunk] = (chunkToPlayerCount[chunk] or 0) + 1
                        if heavy then
                            heavy.recordPresence(map, chunk, tick, 1)
                        end
                    end
                end
            end
        end
    end

   if (#players > 0) then
        local player = players[mRandom(#players)]
        if validPlayer(player) and enemyForce.is_enemy(player.force) then
           local playerCharacter = player.character
            if playerCharacter then
                local map = universe.maps[playerCharacter.surface.index]
                if map then
                    local playerChunk = getChunkByPosition(map, playerCharacter.position)
                    if (playerChunk ~= -1) then
                        local roll = mRandom()
                        local allowingVengence = aiPredicates.canHunt(map, tick) and map.points >= 0
                        local forceVengence = getEnemyStructureCount(map, playerChunk) > 0
                        local centerX, centerY = playerChunk.x, playerChunk.y

                        for i = 1, #playerScanOffsets do
                            local offset = playerScanOffsets[i]
                            local chunk = getChunkByXY(map, centerX + offset[1], centerY + offset[2])
                            if chunk ~= -1 then
                                if chunk[CHUNK_TICK] ~= tick then
                                    chunk[CHUNK_TICK] = tick
                                    processPheromone(map, chunk, true)
                                    if (not chunk.nextHuntTick or chunk.nextHuntTick <= tick) and getNestCount(map, chunk) > 0 then
                                        processNestActiveness(map, chunk)
                                        if allowingVengence and (forceVengence or roll < offset[3]) then
                                            local queue = map.vengenceQueue
                                            queue[chunk] = (queue[chunk] or 0) + 1
                                            chunk.nextHuntTick = tick + COOLDOWN_HUNT
                                        end
                                    end
                                end
                                local squads = map.chunkToSquad[chunk]
                                if squads then
                                    for _, squad in pairs(squads) do
                                        if squad.compressed then
                                            local group = squad.group
                                            if group and group.valid then
                                                squadDecompress(universe, map.surface, squad, nil, playerCharacter, true)
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function mapProcessor.cleanUpMapTables(map, tick)
    chunkQueue.maintain(map, mapUtils.discardChunkState)
    local index = map.cleanupIndex

    local retreats = map.chunkToRetreats
    local rallys = map.chunkToRallys
    local drained = map.chunkToDrained
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    local endIndex = mMin(index + CLEANUP_QUEUE_SIZE, processQueueLength)

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex do
        local chunk = getQueuedChunk(map, x)

        local retreatTick = retreats[chunk]
        if retreatTick and ((tick - retreatTick) > COOLDOWN_RETREAT) then
            retreats[chunk] = nil
        end

        local rallyTick = rallys[chunk]
        if rallyTick and ((tick - rallyTick) > COOLDOWN_RALLY) then
            rallys[chunk] = nil
        end

        local drainTick = drained[chunk]
        if drainTick and ((tick - drainTick) > 0) then
            drained[chunk] = nil
        end
    end

    if (endIndex == processQueueLength) then
        map.cleanupIndex = 1
    else
        map.cleanupIndex = endIndex + 1
    end
end

--[[
    Passive scan to find entities that have been generated outside the factorio event system
--]]
function mapProcessor.scanPlayerMap(map, tick)
    if (map.nextProcessMap == tick) or (map.nextPlayerScan == tick) or
        (map.nextEnemyScan == tick) or (map.nextChunkProcess == tick)
    then
        return
    end
    local index = map.scanPlayerIndex

    local area = map.universe.area
    local offset = area[2]
    local chunkBox = area[1]
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    -- Player buildings are accounted incrementally by build/mine/death events, which also mark
    -- the touched chunks dirty. Rescan dirty chunks first, then a slow background pass as a safety net.
    local dirtyChunks = map.playerDirtyChunks
    if dirtyChunks then
        local scanned = 0
        local visited = 0
        local chunk = next(dirtyChunks)
        while chunk and (scanned <= PLAYER_QUEUE_SIZE) and (visited < 64) do
            visited = visited + 1
            dirtyChunks[chunk] = nil
            local xChunks = map[chunk.x]
            if xChunks and (xChunks[chunk.y] == chunk) then
                chunkBox[1] = chunk.x
                chunkBox[2] = chunk.y
                offset[1] = chunk.x + CHUNK_SIZE
                offset[2] = chunk.y + CHUNK_SIZE
                mapScanPlayerChunk(chunk, map)
                scanned = scanned + 1
            end
            chunk = next(dirtyChunks)
        end
    end

    local endIndex = mMin(index + PLAYER_BACKGROUND_QUEUE_SIZE, processQueueLength)

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex do
        local chunk = getQueuedChunk(map, x)

        if chunk then
            chunkBox[1] = chunk.x
            chunkBox[2] = chunk.y

            offset[1] = chunk.x + CHUNK_SIZE
            offset[2] = chunk.y + CHUNK_SIZE

            mapScanPlayerChunk(chunk, map)
        end
    end

    if (endIndex == processQueueLength) then
        map.scanPlayerIndex = 1
    else
        map.scanPlayerIndex = endIndex + 1
    end
end

function mapProcessor.scanEnemyMap(map, tick)
    if (map.nextProcessMap == tick) or (map.nextPlayerScan == tick) or (map.nextChunkProcess == tick) then
        return
    end

    local index = map.scanEnemyIndex

    local area = map.universe.area
    local offset = area[2]
    local chunkBox = area[1]
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    local endIndex = mMin(index + ENEMY_QUEUE_SIZE, #processQueue)

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex do
        local chunk = getQueuedChunk(map, x)

        if chunk then
            chunkBox[1] = chunk.x
            chunkBox[2] = chunk.y

            offset[1] = chunk.x + CHUNK_SIZE
            offset[2] = chunk.y + CHUNK_SIZE

            mapScanEnemyChunk(chunk, map)
        end
    end

    if (endIndex == processQueueLength) then
        map.scanEnemyIndex = 1
    else
        map.scanEnemyIndex = endIndex + 1
    end
end

function mapProcessor.scanResourceMap(map, tick)
    if (map.nextProcessMap == tick) or (map.nextPlayerScan == tick) or
        (map.nextEnemyScan == tick) or (map.nextChunkProcess == tick)
    then
        return
    end
    local index = map.scanResourceIndex

    local area = map.universe.area
    local offset = area[2]
    local chunkBox = area[1]
    local processQueue = map.processQueue
    local processQueueLength = #processQueue

    local endIndex = mMin(index + RESOURCE_QUEUE_SIZE, processQueueLength)

    if (processQueueLength == 0) then
        return
    end

    for x=index,endIndex do
        local chunk = getQueuedChunk(map, x)

        if chunk then
            chunkBox[1] = chunk.x
            chunkBox[2] = chunk.y

            offset[1] = chunk.x + CHUNK_SIZE
            offset[2] = chunk.y + CHUNK_SIZE

            mapScanResourceChunk(chunk, map)
        end
    end

    if (endIndex == processQueueLength) then
        map.scanResourceIndex = 1
    else
        map.scanResourceIndex = endIndex + 1
    end
end

function mapProcessor.processActiveNests(universe, tick)
    local processActiveNest = universe.processActiveNest
    local chunk = universe.processActiveNestIterator
    local chunkPack
    if not chunk then
        chunk, chunkPack = next(processActiveNest, nil)
    else
        chunkPack = processActiveNest[chunk]
    end
    if not chunk then
        universe.processActiveNestIterator = nil
    else
        universe.processActiveNestIterator = next(processActiveNest, chunk)
        if chunkPack.tick < tick  then
            local map = chunkPack.map
            if (not map) or (not map.surface) or (not map.surface.valid)
                    or universe.maps[map.surface.index] ~= map or not chunkQueue.isLive(map, chunk) then
                processActiveNest[chunk] = nil
                return
            end
            processNestActiveness(map, chunk)
            if (getNestActiveness(map, chunk) == 0) and (getRaidNestActiveness(map, chunk) == 0) then
                processActiveNest[chunk] = nil
            else
                chunkPack.tick = tick + DURATION_ACTIVE_NEST
            end
        end
    end
end


function mapProcessor.processVengence(map)
    local ss = map.vengenceQueue
    local chunk = map.deployVengenceIterator
    if not chunk then
        chunk = next(ss, nil)
    end
    if not chunk then
        map.deployVengenceIterator = nil
        if (tableSize(ss) == 0) then
            map.vengenceQueue = {}
        end
    else
        map.deployVengenceIterator = next(ss, chunk)
        if chunkQueue.isLive(map, chunk) then formVengenceSquad(map, chunk) end
        ss[chunk] = nil
    end
end

function mapProcessor.processNests(map, tick)
    local bases = map.chunkToBase
    local chunks = map.chunkToNests
    local chunk = next(chunks, map.processNestIterator)

    if not chunk then
        map.processNestIterator = nil
        return
    else
        if not chunkQueue.isLive(map, chunk) then
            mapUtils.discardChunkState(map, chunk)
            map.processNestIterator = nil
            return
        end
        processNestActiveness(map, chunk)
        queueNestSpawners(map, chunk, tick)

        if map.universe.NEW_ENEMIES then
            local base = bases[chunk]
            if base and base.thisIsRampantEnemy and ((tick - base.tick) > BASE_PROCESS_INTERVAL) then
               processBase(chunk, map, tick, base)
            end
        end
    end
    map.processNestIterator = chunk
end


local function chooseSquad(map, migrate, attack, tick)
    local settlementsProbability = map.universe.settlementsProbability or settings.global["rampantFixed--settlementsProbability"].value
    if map.canMigrateTick > tick then
        return "attack"
    end
    if migrate and (((map.activeRaidNests == 0) and (map.activeNests == 0)) or (mRandom()<settlementsProbability)) then		-- ((map.activeNests < 10) or (mRandom()<settlementsProbability))
        return "migrate"
    else
        return "attack"
    end
end

local settlerCooldown = 3600	-- ticks
local squadCooldown = 3600 -- ticks, any squad
local function processSpawners(map, tick, iterator, chunks, remoteInterfaceParameters)
    local chunk = next(chunks, map[iterator])
    if not chunk then
        map[iterator] = nil
        return
    end
    if not chunkQueue.isLive(map, chunk) then
        mapUtils.discardChunkState(map, chunk)
        map[iterator] = nil
        return
    end
    if chunk.nextSquadTick and (chunk.nextSquadTick > tick) then
        map[iterator] = chunk
        return
    end

    local migrate = canMigrate(map) and map.hasNonmoddedBiters
    local attack = canAttack(map, tick)
    if not map.nextSquad then
        map.nextSquad = chooseSquad(map, migrate, attack, tick)
    end
    local currentSquad = map.nextSquad
    if (currentSquad == "migrate") then
        if map.universe.builderCount >= map.universe.AI_MAX_BUILDER_COUNT then
            currentSquad = "attack"
        end
    elseif migrate and (map.universe.squadCount >= (map.universe.AI_MAX_SQUAD_COUNT*0.7)) then
        currentSquad = "migrate"
    end
    local squadCreated = false
    if remoteInterfaceParameters then
        currentSquad = "attack"
        squadCreated = formSquads(map, chunk, tick, remoteInterfaceParameters)
    else
        if attack and map.hasNonmoddedBiters and (map.resourceSettleTick < tick) and map.universe.enabledMigration and (map.points >= 10) then
            squadCreated = formResourceSettlers(map, chunk)
            if squadCreated then
                currentSquad = "resource"
            end
        end
        if not squadCreated then
            if migrate and ((currentSquad == "migrate") or ((map.activeNests == 0) and (map.activeRaidNests == 0))) then
                currentSquad = "migrate"
                squadCreated = formSettlers(map, chunk)
            elseif attack then
                squadCreated = formSquads(map, chunk, tick)
            end
        end
    end
    if squadCreated then
        if remoteInterfaceParameters then
            if map.universe.aiPointsPrintSpendingToChat then
                game.print(currentSquad.." отряд создан через удалённый интерфейс")
            end
        else
            if (currentSquad == "migrate") and not (map.state == AI_STATE_MIGRATING) then
                if map.retribution < 1 then
                    if (map.activeRaidNests < 120) and (map.temperament >= 0.3) then
                        map.canMigrateTick = tick + settlerCooldown
                    elseif map.temperament > 0.8 then
                        map.canMigrateTick = tick + settlerCooldown	* 6
                    elseif map.temperament > 0.6 then
                        map.canMigrateTick = tick + settlerCooldown	* 4
                    elseif map.temperament > 0.4 then
                        map.canMigrateTick = tick + settlerCooldown * 2
                    elseif map.temperament > 0.2 then
                        map.canMigrateTick = tick + settlerCooldown
                    else
                        if map.temperament < 0.3 then
                            -- no cooldown
                        else
                            map.canMigrateTick = tick + settlerCooldown
                        end
                    end
                elseif map.retribution < 10 then
                    if map.temperament > 0.8 then
                        map.canMigrateTick = tick + settlerCooldown
                    end
                end
            end
            map.nextSquad = chooseSquad(map, migrate, attack, tick)
            chunk.nextSquadTick = tick + squadCooldown
            if map.universe.aiPointsPrintSpendingToChat then
                game.print(currentSquad.." отряд создан. Следующий — "..map.nextSquad.." отряд")
            end
        end
    end

    map[iterator] = chunk
    if squadCreated==nil then
        map.universe.area[1] = {chunk.x, chunk.y}
        map.universe.area[2] = {chunk.x + 32, chunk.y + 32}
        mapScanEnemyChunk(chunk, map)	-- if no nests then map[iterator] cleared here
    end
    return squadCreated
end

-- delayed main strike of a probe or feint tactic (new behaviour)
local function processFollowUp(map, tick)
    if not canAttack(map, tick) then
        return
    end
    local plan, index = aiBrain.popDueFollowUp(map, tick)
    if plan then
        if formSquads(map, plan.chunk, tick, nil, plan) then
            table.remove(map.ai.followUps, index)
            return true
        end
        plan.tick = tick + 600 -- resources, slot and approach can change; expiry is unchanged
    end
end

function mapProcessor.processSpawners(map, tick, remoteInterfaceParameters)
    if aiBrain.active(map.universe) and (map.fieldBreach or (map.ai and map.ai.followUps[1]))
            and aiBrain.field.breachTruce(map, tick) then
        aiBrain.field.syncTruce(map, tick, true)
    end
    if (map.state ~= AI_STATE_PEACEFUL) then
        local ai = map.ai
        if ai and (not remoteInterfaceParameters) and (ai.followUps[1] ~= nil) and aiBrain.active(map.universe) then
            if processFollowUp(map, tick) then return end
        end
        if (map.state == AI_STATE_MIGRATING) then
            if remoteInterfaceParameters or (map.nextSquad and (map.nextSquad == "attack")) then
                processSpawners(map,
                            tick,
                            "processActiveRaidSpawnerIterator",
                            map.chunkToActiveRaidNest
                            , remoteInterfaceParameters
                            )
            else
                processSpawners(map,
                            tick,
                            "processMigrationIterator",
                            map.chunkToNests
                            , remoteInterfaceParameters
                            )
            end
        elseif (map.state == AI_STATE_AGGRESSIVE) or (map.state == AI_STATE_GROWING) then
            if  map.universe.raidAIToggle and (mRandom() < 0.2) then
                processSpawners(map,
                            tick,
                            "processActiveRaidSpawnerIterator",
                            map.chunkToActiveRaidNest
                            , remoteInterfaceParameters
                            )
            else
                processSpawners(map,
                            tick,
                            "processActiveSpawnerIterator",
                            map.chunkToActiveNest
                            , remoteInterfaceParameters
                            )
            end
        elseif (map.state == AI_STATE_SIEGE) then
            -- The remote caller requests one squad. Ordinary AI processes all its usual queues.
            if processSpawners(map, tick, "processActiveSpawnerIterator", map.chunkToActiveNest, remoteInterfaceParameters)
                and remoteInterfaceParameters then return end
            if processSpawners(map, tick, "processActiveRaidSpawnerIterator", map.chunkToActiveRaidNest, remoteInterfaceParameters)
                and remoteInterfaceParameters then return end
            if (map.activeNests < 3) and (map.points > 5000) and not remoteInterfaceParameters then
               processSpawners(map,
                                tick,
                                "processActiveRaidSpawnerIterator",
                                map.chunkToActiveRaidNest
                                , remoteInterfaceParameters
                                )
            end
            processSpawners(map,
                            tick,
                            "processMigrationIterator",
                            map.chunkToNests
                            , remoteInterfaceParameters
                            )
        else
            if processSpawners(map, tick, "processActiveSpawnerIterator", map.chunkToActiveNest, remoteInterfaceParameters)
                and remoteInterfaceParameters then return end
            processSpawners(map,
                            tick,
                            "processActiveRaidSpawnerIterator",
                            map.chunkToActiveRaidNest
                            , remoteInterfaceParameters
                            )
        end
    end
end

local querySpawners = {area={{0, 0}, {0, 0}}, force="enemy", type={"unit-spawner"}}	-- "turret",
local isForeign = foreignEnemies.isForeign
local sFind = string.find
-- growType = 0 - center
local function growChunk(map, base, chunk, growType)
    local growCenter
    if growType == 0 then
        local universe = map.universe
        local area = querySpawners.area
        area[1][1] = chunk.x
        area[1][2] = chunk.y
        area[2][1] = chunk.x + 32
        area[2][2] = chunk.y + 32
        -- Big Monsters spawners (volcano, invasion spawner) are not copied: their scripts do not know the copies
        local found = map.surface.find_entities_filtered(querySpawners)
        local entities = {}
        for i = 1, #found do
            if not isForeign(found[i].name) then
                entities[#entities + 1] = found[i]
            end
        end
        if #entities == 0 then
            return false
        end
        local newEntity
        for i = 1, 2 do
            local entity = entities[mRandom(#entities)]
            if entity and entity.valid then
                if sFind(entity.name, "rampant", 1, true) then
                    -- the checked spawner itself (was a second random pick, possibly of another kind)
                    newEntity = baseUtils.upgradeEntity(entity, base.alignment, map, nil, true, true)
                else
                    local newPosition = map.surface.find_non_colliding_position(
                        entity.name,
                        entity.position,
                        32,
                        1,
                        true
                    )
                    if newPosition then
                        newEntity = map.surface.create_entity({name = entity.name, position = newPosition, force = entity.force, raise_built = false})
                    end
                end
            end
            -- game.print("thisIsRampantEnemy "..tostring(base.thisIsRampantEnemy))	-- debug
            -- game.print(entity.name.. " from [gps=" .. entity.position.x .. "," .. entity.position.y .. "," .. entity.surface.name .."]")	-- debug
            if newEntity and newEntity.valid then
                -- game.print(newEntity.name.. " to [gps=" .. newEntity.position.x .. "," .. newEntity.position.y .. "," .. entity.surface.name .."]")	-- debug
                chunk.growFails = nil
                registerEnemyBaseStructure(map, newEntity, base)
                if remote.interfaces["kr-creep"] then
                    remote.call("kr-creep", "spawn_creep_at_position", map.surface, newEntity.position)
                else
                    newEntity.spawn_decorations()
                end
                break
            end
        end
        if newEntity and newEntity.valid then
            return true
        else
            chunk.growFails = (chunk.growFails or 0) + 1
            --game.print("Growing chunk: [gps=" .. chunk.x .. "," .. chunk.y .."], can't place "..chunk.growFails.."/5")	-- debug
        end

    end
    return false
end

function mapProcessor.processGrowingBases(universe, tick)
    local growingBases = universe.growingBases
    local baseId
    if universe.growingBasesIterator and growingBases[universe.growingBasesIterator] then
        baseId = next(growingBases, universe.growingBasesIterator)
    else
        baseId = next(growingBases, nil)
    end

    if not baseId then
        universe.growingBasesIterator = nil
        return
    end
    local growingData = growingBases[baseId]
    if not growingData then
        return
    end
    local base = universe.bases[baseId]
    if not base then
        universe.growingBases[baseId] = nil
        universe.growingBasesIterator = nil
        return
    end
    local map = universe.maps[base.mapIndex]
    if not map then
        universe.growingBases[baseId] = nil
        universe.growingBasesIterator = nil
        return
    end
    local surface = map.surface
    if not surface then
        return
    end
    -- if map.state ~= AI_STATE_GROWING then
        -- return
    -- end

    universe.growingBasesIterator = baseId

    if growingData.tick > tick then
        return
    end

    local growed = false
    local chunksCount = 0
    local chunksArray = {}
    for chunk in pairs(base.chunks) do
        chunksCount = chunksCount + 1
        if baseUtils.chunkCanGrow(map, chunk) then
            chunksArray[#chunksArray+1] = chunk
            -- surface.create_trivial_smoke({name = "growing-dust-nonTriggerCloud-rampant", position = {chunk.x + 16, chunk.y + 16}})
        end
    end

    if #chunksArray > 0 then
        growed = growChunk(map, base, chunksArray[mRandom(#chunksArray)], 0)
    end
    if not growed then
        base.growFails = (base.growFails or 0) + 1
        if (base.growFails > 10) then
            if (chunksCount >= 6) and ((not base.forcedGrowthTick) or (base.forcedGrowthTick < tick)) then
                universe.growingBases[baseId] = nil
                universe.growingBasesIterator = nil
            end
        end
    else
        base.growFails = nil
    end

    if base.forcedGrowthTick then
        local evo = game.forces.enemy.get_evolution_factor(map.surface)
        if evo > 0.99 then
            growingData.tick = tick + math.floor(GROWING_COOLDOWN*0.3)
        elseif evo > 0.95 then
            growingData.tick = tick + math.floor(GROWING_COOLDOWN*0.5)
        elseif evo > 0.9 then
            growingData.tick = tick + math.floor(GROWING_COOLDOWN*0.7)
        else
            growingData.tick = tick + GROWING_COOLDOWN
        end
    else
        growingData.tick = tick + GROWING_COOLDOWN
    end

end

function mapProcessor.showGrowingCloud(universe)
    if not universe.growingBases then
        return
    end
    for baseId, growingData in pairs(universe.growingBases) do
        local base = universe.bases[baseId]
        local map
        local surface
        if base then
            map = universe.maps[base.mapIndex]
        end
        if map then
            surface = map.surface
        end
        if surface then
            for chunk, _ in pairs(base.chunks) do
                if baseUtils.chunkCanGrow(map, chunk) then
                    surface.create_trivial_smoke({name = "growing-dust-nonTriggerCloud-rampant", position = {chunk.x + 16, chunk.y + 16}})
                end
            end
        end
    end
end


function mapProcessor.suspendClearedMaps(universe, tick)
    local map
    if not universe.suspendMapsIterator then
        universe.suspendMapsIterator, map = next(universe.maps, nil)
    else
        map = universe.maps[universe.suspendMapsIterator]
    end
    if (not map) or (not map.surface) then
        if map and (not map.suspended) then
            map.suspended = true
            map.suspendCheckTick = tick
        end
        universe.suspendMapsIterator, map = next(universe.maps, universe.suspendMapsIterator)
        return
    end

    if map.surface.name == "nauvis" then
    else
        if not map.suspended then
            local planetAISetting = (universe.planetAISettings[map.surface.name] or universe.planetAISettings["others"])
            if planetAISetting.AI > 1 then
                if (map.activeRaidNests < 1) and (tick - (map.suspendCheckTick or 0) > 3600)then
                    local enemiesFound = false
                    local enemySpawners = map.surface.count_entities_filtered({force = "enemy", type = "unit-spawner", limit = 1})
                    if enemySpawners > 0 then
                        enemiesFound  = true
                    end

                    if planetAISetting.AI == 3 then
                        if not enemiesFound then
                            local segmentedUnits = map.surface.count_entities_filtered({force = "enemy", type = "segmented-unit", limit = 1})
                            if segmentedUnits > 0 then
                                enemiesFound = true
                            end
                        end
                    end

                    if not enemiesFound then
                        map.suspended = true
                        map.suspendCheckTick = tick
                        -- game.print("suspend clear surface:"..map.surface.name)	-- debug map.suspended

                    end

                end
            end
        end
    end
    universe.suspendMapsIterator, map = next(universe.maps, universe.suspendMapsIterator)
end

mapProcessorG = mapProcessor
return mapProcessor
