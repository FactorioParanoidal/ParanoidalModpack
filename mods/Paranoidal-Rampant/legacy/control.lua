-- Copyright (C) 2022  Dimm2101

-- This program is free software: you can redistribute it and/or modify
-- it under the terms of the GNU General Public License as published by
-- the Free Software Foundation, either version 3 of the License, or
-- (at your option) any later version.

-- This program is distributed in the hope that it will be useful,
-- but WITHOUT ANY WARRANTY; without even the implied warranty of
-- MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
-- GNU General Public License for more details.


-- imports

local aiAttackWave = require("legacy/libs/AIAttackWave")
local paranoidal_debug = require("legacy/paranoidal-debug-chat")
local chatNames = require("legacy/libs/ChatNames")
local aiPredicates = require("legacy/libs/AIPredicates")
local aiPlanning = require("legacy/libs/AIPlanning")
local aiBrain = require("legacy/libs/AIBrain")
local flyerAI = require("legacy/libs/FlyerAI")
local heavyTactics = require("legacy/libs/HeavyTactics")
local engineGroupHelpers = require("legacy/libs/EngineGroupHelpers")
local champions = require("legacy/libs/Champions")
local superHives = require("legacy/libs/SuperHives")
local foreignEnemies = require("legacy/libs/ForeignEnemies")
local baseUtils = require("legacy/libs/BaseUtils")
local bitersEnrage = require("legacy/libs/BitersEnrage")
local biterSupressors = require("legacy/libs/BiterSupressors")
local config = require("legacy/config")
local constants = require("legacy/libs/Constants")
local chunkProcessor = require("legacy/libs/ChunkProcessor")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
local demolisherUtils = require("legacy/libs/DemolisherUtils")
local chunkUtils = require("legacy/libs/ChunkUtils")
local GUI_Elements = require("legacy/libs/GUI_Elements")
local mapProcessor = require("legacy/libs/MapProcessor")
local mapUtils = require("legacy/libs/MapUtils")
local mathUtils = require("legacy/libs/MathUtils")
local pheromoneUtils = require("legacy/libs/PheromoneUtils")
local squadAttack = require("legacy/libs/SquadAttack")
local squadCompression = require("legacy/libs/SquadCompression")
local squadDefense = require("legacy/libs/SquadDefense")
local stringUtils = require("legacy/libs/StringUtils")
local tests = require("legacy/libs/Tests")
local undergroundAttack = require("legacy/libs/UndergroundAttack")
local unitGroupUtils = require("legacy/libs/UnitGroupUtils")
local unitUtils = require("legacy/libs/UnitUtils")
local upgrade = require("legacy/Upgrade")
local peacefulMap = require("legacy/libs/PeacefulMap")

local hasSpaceAgeMod = (script.active_mods["space-age"] and not script.active_mods["paranoidal-space-age-filter"])

require("legacy/remote_interface")

-- constants
local BASE_CHANGING_CHANCE = constants.BASE_CHANGING_CHANCE

local AI_SETTLER_COST = constants.AI_SETTLER_COST

local RECOVER_NEST_COST = constants.RECOVER_NEST_COST
local RECOVER_WORM_COST = constants.RECOVER_WORM_COST

local RETREAT_GRAB_RADIUS = constants.RETREAT_GRAB_RADIUS

local RETREAT_SPAWNER_GRAB_RADIUS = constants.RETREAT_SPAWNER_GRAB_RADIUS

local PROCESS_QUEUE_SIZE = constants.PROCESS_QUEUE_SIZE

local DEFINES_WIRE_TYPE_RED = defines.wire_type.red
local DEFINES_WIRE_TYPE_GREEN = defines.wire_type.green

local ENERGY_THIEF_CONVERSION_TABLE = constants.ENERGY_THIEF_CONVERSION_TABLE
local ENERGY_THIEF_LOOKUP = constants.ENERGY_THIEF_LOOKUP

local SURFACE_IGNORED = constants.SURFACE_IGNORED
local OVERDAMAGEPROTECTION_THRESHOLD = constants.OVERDAMAGEPROTECTION_THRESHOLD

local VANILLA_ENTITIES = constants.VANILLA_ENTITIES
-- imported functions

local processSupression = biterSupressors.processSupression
local biterSupressionType = biterSupressors.supressionType

local isRampantSetting = stringUtils.isRampantSetting

local canMigrate = aiPredicates.canMigrate

local convertTypeToDrainCrystal = unitUtils.convertTypeToDrainCrystal

local squadDispatch = squadAttack.squadDispatch
local processDecompressQueue = squadCompression.processDecompressQueue
local nonRampantCompressedSquads = squadCompression.nonRampantCompressedSquads
local removeOneTickImmunity = squadCompression.removeOneTickImmunity
local onUnitPreKilled = squadCompression.onUnitPreKilled

local createUndergroudAttack = undergroundAttack.createUndergroudAttack
local enrageBitersInRange = bitersEnrage.enrageBitersInRange
-- local addDebugButton = tests.addDebugButton
-- local onDebugElementClick = tests.onDebugElementClick
-- local debug_onUnitDamaged = tests.debug_onUnitDamaged
local in_debug_list = tests.in_debug_list

local cleanUpMapTables = mapProcessor.cleanUpMapTables

local positionToChunkXY = mapUtils.positionToChunkXY

local processMapAIs = aiPlanning.processMapAIs


local processVengence = mapProcessor.processVengence
local processSpawners = mapProcessor.processSpawners

local processStaticMap = mapProcessor.processStaticMap

local disperseVictoryScent = pheromoneUtils.disperseVictoryScent

local getChunkByPosition = mapUtils.getChunkByPosition

local entityForPassScan = chunkUtils.entityForPassScan
local needReplacement = chunkUtils.needReplacement

local processPendingChunks = chunkProcessor.processPendingChunks
local processScanChunks = chunkProcessor.processScanChunks
local processPendingMutations = chunkProcessor.processPendingMutations

local processMap = mapProcessor.processMap
local processPlayers = mapProcessor.processPlayers
local scanEnemyMap = mapProcessor.scanEnemyMap
local scanPlayerMap = mapProcessor.scanPlayerMap
local scanResourceMap = mapProcessor.scanResourceMap
local suspendClearedMaps = mapProcessor.suspendClearedMaps

local processNests = mapProcessor.processNests
local processGrowingBases = mapProcessor.processGrowingBases

local rallyUnits = aiAttackWave.rallyUnits
local processBuilders = aiAttackWave.processBuilders
local processNonRampantBuilders = aiAttackWave.processNonRampantBuilders

local recycleBases = baseUtils.recycleBases

local deathScent = pheromoneUtils.deathScent
local victoryScent = pheromoneUtils.victoryScent

local createSquad = unitGroupUtils.createSquad

local createBase = baseUtils.createBase
local findNearbyBase = baseUtils.findNearbyBase

local processActiveNests = mapProcessor.processActiveNests

local getDeathGenerator = chunkPropertyUtils.getDeathGenerator

local retreatUnits = squadDefense.retreatUnits

local accountPlayerEntity = chunkUtils.accountPlayerEntity
local unregisterEnemyBaseStructure = chunkUtils.unregisterEnemyBaseStructure
local registerEnemyBaseStructure = chunkUtils.registerEnemyBaseStructure
local makeImmortalEntity = chunkUtils.makeImmortalEntity

local registerResource = chunkUtils.registerResource
local unregisterResource = chunkUtils.unregisterResource

local processSquads = squadAttack.processSquads

local processCompression = squadCompression.processCompression

local upgradeEntity = baseUtils.upgradeEntity
local rebuildNativeTables = baseUtils.rebuildNativeTables

local mRandom = math.random

local tRemove = table.remove

local sFind = string.find
local sSub = string.sub
local ShowNewBaseAligments = baseUtils.ShowNewBaseAligments
local thisIsNewEnemyPosition = chunkPropertyUtils.thisIsNewEnemyPosition

local mMax = math.max
local mMin = math.min

-- local references to global

local universe -- manages the chunks that make up the game universe

-- assigned after onEntityDamaged; registers on_entity_damaged only while it can have an effect
local updateEntityDamagedHandler

-- hook functions

local function onIonCannonFired(event)
    --[[
        event.force, event.surface, event.player_index, event.position, event.radius
    --]]
    local map = universe.maps[event.surface.index]
    if not map then
        return
    end
    map.retribution = map.retribution + 1
    map.vengenceLimiter = 0
    map.ionCannonBlasts = map.ionCannonBlasts + 1
    map.points = map.points + 4000
    if universe.aiPointsPrintGainsToChat then
        game.print(map.surface.name .. ": Очки: +" .. 4000 .. ". [Ионная пушка] Всего: " .. string.format("%.2f", map.points))
    end

    local chunk = getChunkByPosition(map, event.position)
    if (chunk ~= -1) then
        rallyUnits(chunk, map, event.tick)
    end
end


local function hookEvents()
    if settings.startup["ion-cannon-radius"] then
        local interface = remote.interfaces.orbital_ion_cannon
        if interface and interface.on_ion_cannon_fired then
            local id = remote.call("orbital_ion_cannon", "on_ion_cannon_fired")
            if type(id) == "number" and id > 0 and id <= 4294967295 and id % 1 == 0 then
                script.on_event(id, onIonCannonFired)
            end
        end
    end
end


local function onLoad()
    universe = storage.universe
    hookEvents()
    updateEntityDamagedHandler()
end

local function onChunkGenerated(event)
    -- queue generated chunk for delayed processing, queuing is required because
    -- some mods (RSO) mess with chunk as they are generated, which messes up the
    -- scoring.
    local map = universe.maps[event.surface.index]
    if map then
        local p = event.area.left_top
        chunkProcessor.queueGeneratedChunk(map, p.x, p.y)
    end
end

local function onChunkDeleted(event)
    local surfaceIndex = event.surface_index
    local map = universe.maps[surfaceIndex]
    if map then
        local positions = event.positions
        for i=1,#positions do
            local position = positions[i]
            local x = position.x * 32
            local y = position.y * 32
            chunkProcessor.cancelGeneratedChunk(map, x, y)
            local chunk = mapUtils.getChunkByXY(map, x, y)
            if chunk ~= -1 then
                mapUtils.removeChunkFromMap(map, chunk)
            end
        end
    end
end

local function prepMap(surface)
    local surfaceIndex = surface.index

    if not universe.maps then
        universe.maps = {}
    end

    if SURFACE_IGNORED(surface, universe) then
        return
    end

    paranoidal_debug.print("Rampant: индексирование поверхности " .. tostring(surface.index), surface)

    local map = universe.maps[surfaceIndex]
    if not map then
        map = {}
        universe.maps[surfaceIndex] = map
    end

    universe.baseGeneration = (universe.baseGeneration or 0) + 1
    map.baseGeneration = universe.baseGeneration
    map.processedChunks = 0
    map.processQueue = {}
    map.chunkQueueSlots = {}
    map.chunkQueueHoles = nil
    map.chunkQueueRebuild = nil
    map.processIndex = 1
    map.cleanupIndex = 1
    map.scanPlayerIndex = 1
    map.scanResourceIndex = 1
    map.scanEnemyIndex = 1
    map.processStaticIndex = 1
    map.outgoingScanWave = true
    map.outgoingStaticScanWave = true

    map.chunkToPlayerTurrets = {}
    map.chunkToBase = {}
    map.chunkToNests = {}
    map.chunkToTurrets = {}
    map.chunkToTraps = {}
    map.chunkToUtilities = {}
    map.chunkToHives = {}
    map.chunkToPlayerBase = {}
    map.chunkToPlayerBaseDetection = {}
    map.chunkToResource = {}

    map.chunkToSquad = {}

    map.chunkToRetreats = {}
    map.chunkToRallys = {}

    map.chunkToPassable = {}
    map.chunkToPathRating = {}
    map.chunkToDeathGenerator = {}
    map.chunkToDrained = {}
    map.chunkToVictory = {}
    map.chunkToActiveNest = {}
    map.chunkToActiveRaidNest = {}

    map.nextChunkSort = 0
    map.nextChunkSortTick = 0

    map.deployVengenceIterator = nil
    map.recycleBaseIterator = nil
    map.processActiveSpawnerIterator = nil
    map.processActiveRaidSpawnerIterator = nil
    map.processMigrationIterator = nil
    map.processNestIterator = nil
    map.victoryScentIterator = nil

    map.chunkScanCounts = {}
    map.chunkFactionCounts = {}

    map.enemiesToSquad = {}
    map.enemiesToSquad.len = 0
    map.chunkRemovals = {}
    map.processActiveNest = {}
    map.tickActiveNest = {}

    map.emptySquadsOnChunk = {}

    map.surface = surface
    map.universe = universe
    map.suspended = false

    map.vengenceQueue = {}
    map.points = 0
    map.state = constants.AI_STATE_AGGRESSIVE
    map.baseId = 0
    map.squads = nil
    map.pendingAttack = nil
    map.building = nil

    map.canAttackTick = 0
    map.canMigrateTick = 0

    map.drainPylons = {}
    map.groupNumberToSquad = {}
    map.activeRaidNests = 0
    map.activeNests = 0
    map.destroyPlayerBuildings = 0
    map.lostEnemyUnits = 0
    map.lostEnemyBuilding = 0
    map.rocketLaunched = 0
    map.builtEnemyBuilding = 0
    map.ionCannonBlasts = 0
    map.artilleryBlasts = 0

    map.vengenceLimiter = 0
    map.squadsGenerated = 0	-- (every 20 active Nests chunks = 1 max squad in agressive mode), aiAttackWave.formSquads
    map.temperament = 0.5
    map.temperamentScore = 0
    map.firstStateTick = 0
    map.truceEndTick = -1
    map.stateTick = 0

    map.nextPlayerScan = 0

    map.basesToGrow = {}

    -- universe settings before 2.0
    map.maxPoints = 0
    map.attackWaveMaxSize = 0
    map.rallyThreshold = 0
    map.formSquadThreshold = 0
    map.raiding_minimum_base_threshold = 0
    map.no_pollution_attack_threshold = 0
    map.retribution = 0
    map.undergroundAttackProbability = 0

    map.finalSquadCost = 0
    map.finalVengenceSquadCost = 0
    map.attackWaveDeviation = 0
    map.attackWaveUpperBound = 0
    map.settlerWaveSize = 0
    map.settlerWaveDeviation = 0
    map.kamikazeThreshold = 0
    map.buildingsLvl = 1

    map.replaceModedNests = constants.IS_VANILLA_BITERS_SURFACE(map.surface)		-- to do: Clean up the mess here
    map.hasNonmoddedBiters = constants.IS_VANILLA_BITERS_SURFACE(map.surface)
    map.nextDemolisherAttackTick = 0
    map.supressionData = {supressionEndTick = 0, supressionType = 0, evo = nil}

    map.siegeTick = 0
    map.resourceSettleTick = 0
    --

    -- LuaChunkIterator is a LuaObject, used as resumable storage by OreRadar
    -- and FactorySearch. The processor checks validity before every batch.
    map.indexing = true
    map.chunkIterator = surface.get_chunks()
    map.firstStateTick = game.tick
end

local function setNewEnemySide()
    universe["ALLOW_OTHER_ENEMIES"] = settings.startup["rampantFixed--allowOtherEnemies"].value
    universe["NEW_ENEMIES_SIDE"] = settings.startup["rampantFixed--newEnemiesSide"].value
end

-- Paranoidal: rules of the safety settings. One local table: the main chunk of control.lua is at the limit of
-- 200 local variables.
local safeRules = {}
do
    -- the wooden railway of JunkTrain3 is never made safe: enemies may destroy it, and its wear
    -- (damage from fast trains) needs a destructible rail
    local NEVER_SAFE = {
        ["straight-scrap-rail"] = true,
        ["half-diagonal-scrap-rail"] = true,
        ["curved-scrap-rail"] = true,
        ["curved-scrap-rail-b"] = true,
        ["rail-signal-scrap"] = true,
        ["rail-chain-signal-scrap"] = true,
        ["train-stop-scrap"] = true,
    }

    -- big electric poles of the setting "rampantFixed--safeBuildings-bigElectricPoles", by tier.
    -- Only this list: wooden and other long-distance poles are never made safe.
    local BIG_POLE_TIER = {
        ["big-electric-pole"] = 1,
        ["lighted-big-electric-pole"] = 1,
        ["bob-big-electric-pole-2"] = 2,
        ["lighted-bob-big-electric-pole-2"] = 2,
        ["bob-big-electric-pole-3"] = 3,
        ["lighted-bob-big-electric-pole-3"] = 3,
        ["bob-big-electric-pole-4"] = 4,
        ["lighted-bob-big-electric-pole-4"] = 4,
    }
    -- setting value -> lowest safe tier (5: none)
    safeRules.BIG_POLE_MIN_SAFE_TIER = {
        ["none"] = 5,
        ["tier-3-4"] = 3,
        ["all"] = 1,
    }

    -- Neighbours. A big pole or a lamp that blocks units is not made safe when another such pole or lamp stands closer
    -- than WALL_GAP to it (the largest unit of the build is 1.28 tiles wide). Checked only when it would be made safe
    -- (built or rebuilt), on a small area around it.
    local WALL_GAP = 1.3
    local wallNeighbourQuery = {area = nil, type = {"electric-pole", "lamp"}}
    local wallPieceCache = {}	-- entity name -> boolean; prototype data, same on every peer, not saved

    local function isWallPiece(entity)
        local name = entity.name
        local piece = wallPieceCache[name]
        if piece == nil then
            piece = false
            if BIG_POLE_TIER[name] or (entity.type == "lamp") then
                local prototype = entity.prototype
                local mask = prototype.collision_mask
                -- units collide with the "player" layer; hidden lamps of lighted poles have neither it nor player-creation
                piece = (mask and mask.layers and mask.layers.player and prototype.has_flag("player-creation")
                    and not prototype.hidden) and true or false
            end
            wallPieceCache[name] = piece
        end
        return piece
    end

    local function hasWallNeighbour(entity)
        local box = entity.bounding_box
        local leftTop = box.left_top
        local rightBottom = box.right_bottom
        wallNeighbourQuery.area = {{leftTop.x - WALL_GAP, leftTop.y - WALL_GAP},
                                   {rightBottom.x + WALL_GAP, rightBottom.y + WALL_GAP}}
        local found = entity.surface.find_entities_filtered(wallNeighbourQuery)
        wallNeighbourQuery.area = nil
        for i = 1, #found do
            local other = found[i]
            if (other ~= entity) and isWallPiece(other) then
                return true
            end
        end
        return false
    end

    function safeRules.entityIsImmortal(entity)
        local name = entity.name
        if NEVER_SAFE[name] then
            return false
        end
        local tier = BIG_POLE_TIER[name]
        if tier then
            -- set by onModSettingsChange; a save from before the setting existed reads it here once
            local minTier = universe.safeBigPoleMinTier
            if not minTier then
                minTier = safeRules.BIG_POLE_MIN_SAFE_TIER[settings.global["rampantFixed--safeBuildings-bigElectricPoles"].value] or 5
                universe.safeBigPoleMinTier = minTier
            end
            if tier < minTier then
                return false
            end
        elseif not (universe.safeEntities[entity.type] or universe.safeEntities[name]) then
            return false
        end
        if isWallPiece(entity) and hasWallNeighbour(entity) then
            return false
        end
        return true
    end

    -- Once per save, safe big poles and lamps placed before the neighbour rule follow it (big poles and lamps of the player
    -- forces that are indestructible and stand next to another such pole or lamp). Hidden lamps of lighted poles and
    -- other service entities are not wall pieces and are not touched.
    function safeRules.unprotectExistingWalls()
        if universe.paranoidalSafeWallsChecked then
            return
        end
        universe.paranoidalSafeWallsChecked = true
        local forces = universe.activePlayerForces
        if not (forces and forces[1]) then
            return
        end
        local poleNames = {}
        for name in pairs(BIG_POLE_TIER) do
            if prototypes.entity[name] then
                poleNames[#poleNames + 1] = name
            end
        end
        for _, surface in pairs(game.surfaces) do
            local candidates = surface.find_entities_filtered({type = "lamp", force = forces})
            if poleNames[1] then
                local poles = surface.find_entities_filtered({name = poleNames, force = forces})
                for i = 1, #poles do
                    candidates[#candidates + 1] = poles[i]
                end
            end
            for i = 1, #candidates do
                local entity = candidates[i]
                if entity.valid and (not entity.destructible) and isWallPiece(entity) and hasWallNeighbour(entity) then
                    entity.destructible = true
                end
            end
        end
    end
end
local entityIsImmortal = safeRules.entityIsImmortal
aiBrain.field.isProtected = entityIsImmortal

local function onBuild(event)
    local entity = event.created_entity or event.entity
    if entity.valid then
--		game.print("onBuild.."..entity.name)
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        if (entity.type == "resource") and (entity.force.name == "neutral") then
            registerResource(entity, map)
        else
            accountPlayerEntity(entity, map, true, false)
            if universe.safeBuildings and universe.activePlayerForceSet and universe.activePlayerForceSet[entity.force.name] then
                if entityIsImmortal(entity) then
                    entity.destructible = false
                end
            end
            if aiBrain.active(universe) then aiBrain.field.observe(map, entity, true) end
        end
    end
end

local function onMine(event)
    local entity = event.entity
    if entity.valid then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        if (entity.type == "resource") and (entity.force.name == "neutral") then
            if (entity.amount == 0) then
                unregisterResource(entity, map)
            end
        else
            accountPlayerEntity(entity, map, false, false)
        end
    end
end

-----------------
-- Prototype data is constant during a session: cache by entity name (not saved, identical on every peer).
local deathPrototypeInfo = {}
local function getDeathPrototypeInfo(entity)
    local entityName = entity.name
    local info = deathPrototypeInfo[entityName]
    if not info then
        info = {
            type = entity.type,
            notInKillStatistics = entity.prototype.has_flag("not-in-kill-statistics"),
            -- Big Monsters / mferrari enemies: their deaths are not Rampant's losses (libs/ForeignEnemies.lua)
            foreign = foreignEnemies.isForeign(entityName)
        }
        deathPrototypeInfo[entityName] = info
    end
    return info
end

-- Runtime setting cache, reset in onModSettingsChange.
local chainVengenceCoefficient

local function onDeath(event)
    local entity = event.entity
    if entity.valid then
        champions.onDied(universe, event)	-- champions drop one big artifact instead of their loot
        local surface = entity.surface
        local map = universe.maps[surface.index]
        if not map then
            return
        end
        local entityForceName = entity.force.name
        if (entityForceName == "neutral") then
            if (entity.name == "cliff") then
                entityForPassScan(map, entity)
            end
            return
        end
        local prototypeInfo = getDeathPrototypeInfo(entity)
        if prototypeInfo.notInKillStatistics then
            return
        end
        local entityPosition = entity.position
        local chunk = getChunkByPosition(map, entityPosition)
        local cause = event.cause
        local tick = event.tick
        local entityType = prototypeInfo.type
        if (entityForceName == "enemy") then

            local artilleryBlast = (cause and cause.valid and
                                    ((cause.type == "artillery-wagon") or (cause.type == "artillery-turret")))

            if prototypeInfo.foreign then
                artilleryBlast = false	-- Big Monsters enemies: not Rampant's losses, no counter-battery or retribution
            elseif not artilleryBlast then
                local incomingRange = 0
                if cause and cause.valid then
                    local causePosition = cause.position
                    incomingRange = mathUtils.euclideanDistancePoints(entityPosition.x, entityPosition.y, causePosition.x, causePosition.y)
                    if incomingRange >= 90 then
                        artilleryBlast = true
                    end
                end


            end

            if artilleryBlast then
                map.artilleryBlasts = map.artilleryBlasts + 1
                if aiBrain.active(universe) then
                    aiBrain.recordArtillery(map, cause, tick)	-- counter-battery targets
                end
                map.vengenceLimiter = 0
                map.retribution = map.retribution + 0.002
                if map.supressionData then
                     map.supressionData.artilleryEffectTick = game.tick + 5 * 3600
                end

                if cause and cause.valid and (cause.type == "electric-turret") then
                    if mRandom() < 0.005 then
                        entity.surface.create_entity({
                            name = "targetDummyPlasma-rampant",
                            position = entityPosition,
                            force = "enemy",
                            })
                    end
                end
            end

            if (entityType == "unit") then
                if event.force and (event.force.name ~= "enemy") and not prototypeInfo.foreign then
                    map.lostEnemyUnits = map.lostEnemyUnits + 1
                    if (chunk ~= -1) then
                        -- drop death pheromone where unit died
                        deathScent(map, chunk)
                        if not chainVengenceCoefficient then
                            chainVengenceCoefficient = settings.global["rampantFixed--chainVengenceCoefficient"].value	-- 0.6 default
                        end
                        local vengenceOffset = chainVengenceCoefficient ^ map.vengenceLimiter
                        if (chunk.nextSquadTick and (chunk.nextSquadTick < tick)) and (not surface.peaceful_mode) and (mRandom() < (map.rallyThreshold * vengenceOffset)) then
                            rallyUnits(chunk, map, tick)
                        end
                    end
                    -- Paranoidal: losses are counted on any chunk. Water and other impassable chunks are not registered,
                    -- and flights approach shore targets over them: the break-off and the learning missed those losses
                    if aiBrain.active(universe) then
                        -- learning: what kills the units, which squad lost it
                        local damageType = event.damage_type
                        if damageType then
                            aiBrain.recordUnitDamage(map, damageType.name)
                        end
                        local commandable = entity.commandable
                        local group = commandable and commandable.parent_group
                        local squad = group and universe.groupNumberToSquad[group.unique_id]
                        if squad and aiBrain.field.modeCurrent(map, squad) then
                            local hostileLoss = universe.activePlayerForceSet and universe.activePlayerForceSet[event.force.name]
                            if hostileLoss and squad.feintPlan then aiBrain.feintContact(map,squad,entityPosition,cause,event.force.name,tick) end
                            local adverse
                            if hostileLoss and universe.colonyMind then
                                adverse = aiBrain.colony.loss(map, squad, entityPosition, event.force.name, cause, tick, entity)
                            end
                            if squad.flight then
                                flyerAI.onLoss(map, squad, entity, tick, hostileLoss, entityPosition)
                            else
                                local retreat = aiBrain.onSquadUnitLost(map, squad, entity)
                                local beatenRaid
                                if hostileLoss then
                                    local threshold = retreat and squad.startSize * squad.retreatAt or nil
                                    beatenRaid = aiBrain.field.recordRaidLoss(map, squad, threshold, tick, entityPosition, entity, event.force.name, aiBrain)
                                    if adverse then aiBrain.colony.approachLoss(map, squad, entityPosition, event.force.name, adverse, tick, aiBrain.field) end
                                end
                                if retreat then squadAttack.retreatSquad(map, squad, beatenRaid) end
                            end
                        end
                    end
                end
                -- a squad that does not dig in keeps its packs: the pack of the killed carrier moves on
                local dugIn = artilleryBlast and universe.undergroundAttack and aiBrain.heavyScriptsAllowed(universe)
                    and undergroundAttack.onUnitKilled_DigIn(map, entity, cause)
                if not dugIn then
                    squadCompression.onUnitKilled(universe, surface, entity, event.force, cause)
                end
            elseif (entityType == "segmented-unit") then
                if map.nextDemolisherAttackTick then
                    map.nextDemolisherAttackTick = mMax(game.tick, map.nextDemolisherAttackTick) + 5*3600
                end
            elseif prototypeInfo.foreign and ((entityType == "unit-spawner") or (entityType == "turret")) then
                -- a Big Monsters structure: no points, rally or enrage; its worms leave the turret count
                unregisterEnemyBaseStructure(map, entity, event.damage_type)
            elseif event.force and (event.force.name ~= "enemy") and
                ((entityType == "unit-spawner") or (entityType == "turret"))
            then
                map.vengenceLimiter = 0
                local pointsGain = 0
                if (entityType == "unit-spawner") then
                    if aiBrain.active(universe) and universe.activePlayerForceSet
                            and universe.activePlayerForceSet[event.force.name] then
                        aiBrain.field.loseNest(map, chunk, tick)
                    end
                    if artilleryBlast then
                        map.retribution = map.retribution + 0.018	-- additional retribution points
                    end
                    if universe.aiDifficulty ~= "Hard" then
                        pointsGain = RECOVER_NEST_COST * 0.2
                    else
                        pointsGain = RECOVER_NEST_COST
                    end
                else
                    if universe.aiDifficulty ~= "Hard" then
                        pointsGain = RECOVER_WORM_COST * 0.01
                    else
                        pointsGain = RECOVER_WORM_COST
                    end
                end

                if artilleryBlast then
                    pointsGain = pointsGain * 1.2
                end

                map.points = map.points + pointsGain
                if universe.aiPointsPrintGainsToChat and (pointsGain > 0) then
                        game.print(map.surface.name .. ": Очки: +" .. pointsGain .. ". [Потеря червя или гнезда] Всего: " .. string.format("%.2f", map.points))
                end

                -- if (chunk ~= -1) then	-- spawn too many nests in late game
                    -- local baseFromChunk = map.chunkToBase[chunk]
                    -- if baseFromChunk then
                        -- baseFromChunk.forcedGrowthTick = tick + 15*3600
                        -- if not universe.growingBases[baseFromChunk.id] then
                            -- universe.growingBases[baseFromChunk.id] = {tick = tick}
                        -- end
                    -- end
                -- end
                if aiBrain.active(universe) and event.damage_type then
                    local base = map.chunkToBase[chunk]
                    if base then
                        aiBrain.recordStructureDamage(base, event.damage_type.name)	-- mutations adapt to it
                    end
                end
                unregisterEnemyBaseStructure(map, entity, event.damage_type)

                -- Paranoidal: a fallen super-hive brings AI points for revenge and an avenger (libs/SuperHives.lua)
                local avenger = superHives.onDied(universe, map, entity)
                if avenger and settings.global[champions.SETTING].value and (not surface.peaceful_mode)
                    and (map.state ~= constants.AI_STATE_PEACEFUL) then
                    champions.spawnNow(universe, surface.index, avenger)
                end

                if (chunk ~= -1) then
                    if (chunk.nextSquadTick and (chunk.nextSquadTick < tick)) then
                        rallyUnits(chunk, map, tick)
                    end
                    if cause and cause.valid and (cause.type == "character") and aiBrain.heavyScriptsAllowed(universe) then
                        enrageBitersInRange(map, cause.position, getChunkByPosition(map, cause.position), tick)
                    end
                    -- if artilleryBlast and cause and cause.valid then
                        -- retreatUnits(chunk,
                                     -- cause,
                                     -- map,
                                     -- tick,
                                     -- RETREAT_SPAWNER_GRAB_RADIUS)
                    -- end
                end
            else
                local entityUnitNumber = entity.unit_number
                local pair = map.drainPylons[entityUnitNumber]
                if pair then
                    local target = pair[1]
                    local pole = pair[2]
                    if target == entity then
                        map.drainPylons[entityUnitNumber] = nil
                        if pole.valid then
                            map.drainPylons[pole.unit_number] = nil
                            pole.die()
                        end
                    elseif (pole == entity) then
                        map.drainPylons[entityUnitNumber] = nil
                        if target.valid then
                            map.drainPylons[target.unit_number] = nil
                            target.destroy()
                        end
                    end
                end
            end

        elseif (entityForceName ~= "enemy") then
            local creditNatives = false
            if event.force and event.force.name == "enemy" and universe.activePlayerForceSet
                    and universe.activePlayerForceSet[entityForceName] then
                creditNatives = true
                if (chunk ~= -1) then
                    victoryScent(map, chunk, entityType)
                end

                local drained = (entityType == "electric-turret") and map.chunkToDrained[chunk]
                if cause or (drained and (drained - tick) > 0) then
                    if not cause or (cause.valid and ENERGY_THIEF_LOOKUP[cause.name]) then
                        local conversion = ENERGY_THIEF_CONVERSION_TABLE[entityType]
                        if conversion then
                            local newEntity = surface.create_entity({
                                    position=entity.position,
                                    name=convertTypeToDrainCrystal(entity.force.get_evolution_factor(surface), conversion),
                                    direction=entity.direction,
                                    quality=entity.quality
                            })
                            if newEntity and newEntity.valid then
                                if conversion == "pole" then
                                    local targetEntity = surface.create_entity({
                                            position=entity.position,
                                            name="pylon-target-rampant",
                                            direction=entity.direction,
                                            quality=entity.quality
                                    })
                                    if targetEntity and targetEntity.valid then
                                        targetEntity.backer_name = ""
                                        local pair = {targetEntity, newEntity}
                                        map.drainPylons[targetEntity.unit_number] = pair
                                        map.drainPylons[newEntity.unit_number] = pair
                                        local connector = entity.get_wire_connector(defines.wire_connector_id.pole_copper, false)
                                        local replacement = newEntity.get_wire_connector(defines.wire_connector_id.pole_copper, true)
                                        if connector and replacement then
                                            for _, wire in pairs(connector.connections) do
                                                if wire.target.valid then replacement.connect_to(wire.target, true) end
                                            end
                                        end
                                    else
                                        newEntity.destroy() -- never leave one half of the drain pylon
                                    end
                                elseif newEntity.backer_name then
                                    newEntity.backer_name = ""
                                end
                            end
                        end
                    end
                end
            elseif (entityType == "resource") and (entityForceName == "neutral") then
                if (entity.amount == 0) then
                    unregisterResource(entity, map)
                end
            end
            if creditNatives and universe.activePlayerForceSet and universe.activePlayerForceSet[entityForceName] then
                if universe.safeBuildings and entityIsImmortal(entity) and makeImmortalEntity(surface, entity) then
                    return  -- a replacement is not a meaningful victory for the attacker
                end
                accountPlayerEntity(entity, map, false, creditNatives)
                local causeCommandable = (entityType ~= "wall") and cause and cause.valid and (cause.type == "unit") and cause.commandable
                local causeGroup = causeCommandable and causeCommandable.parent_group
                if causeGroup then
                    local squad = universe.groupNumberToSquad[causeGroup.unique_id]
                    if squad then
                        squad.kills = (squad.kills or 0) + 1
                        if aiBrain.field.modeCurrent(map, squad) then
                            local credit = aiBrain.onSquadKill(squad, entity)
                            local exact = aiBrain.field.confirmObjective(map, squad, entity, tick, credit, entityPosition)
                            if universe.colonyMind and (exact or (credit and credit >= 2)) then
                                aiBrain.colony.hit(map, squad, entityPosition, entityForceName, tick, cause, entity)
                            end
                            aiBrain.field.recordBreach(map, squad, chunk, tick, cause, entityForceName)
                        end
                    end
                end
           else
                accountPlayerEntity(entity, map, false, creditNatives)
            end
        end
    end
end

local function onEnemyBaseBuild(event)
    local entity = event.entity
    if entity.valid then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end

        if map.suspended then
            map.suspended = false
            map.suspendCheckTick = event.tick
        end

        local chunk = getChunkByPosition(map, entity.position)
        if (chunk ~= -1) then
            local base
            if universe.NEW_ENEMIES then
                local thisIsRampantEnemy = false
                base = findNearbyBase(map, chunk, constants.MAXIMUM_BASE_RADIUS, BASE_CHANGING_CHANCE)
                if not base then
                    thisIsRampantEnemy = map.hasNonmoddedBiters and thisIsNewEnemyPosition(universe, chunk.x, chunk.y)
                    base = createBase(map,
                                      chunk,
                                      event.tick,
                                      thisIsRampantEnemy)
                end
                if map.hasNonmoddedBiters and base and base.thisIsRampantEnemy then
                    if needReplacement(map, entity) then	-- if change this, look also chunkUtils.initialScan
                        entity = upgradeEntity(entity,
                                           base.alignment,
                                           map, nil, true) or entity
                    end
                end
            end
            if entity and entity.valid then
                event.entity = registerEnemyBaseStructure(map, entity, base)
            end
        else
            local x,y = positionToChunkXY(entity.position)
            onChunkGenerated({
                    surface = entity.surface,
                    area = {
                        left_top = {
                            x = x,
                            y = y
                        }
                    }
            })
        end
    end
end

local function onSurfaceTileChange(event)
    local surfaceIndex = event.surface_index or (event.robot and event.robot.surface and event.robot.surface.index)
    local map = universe.maps[surfaceIndex]
    local common = event.tile and event.tile.name
    if not map or (common and common ~= "landfill" and not sFind(common, "water")) then return end

    local seen = {}
    local tiles = event.tiles
    for i = 1, #tiles do
        local tile = tiles[i]
        if common or tile.name == "landfill" or sFind(tile.name, "water") then
            local p = tile.position
            local x, y = positionToChunkXY(p.x and p or {x = p[1], y = p[2]})
            local column = seen[x]
            if not column then column = {}; seen[x] = column end
            if not column[y] then
                column[y] = true
                local chunk = mapUtils.getChunkByXY(map, x, y)
                if chunk ~= -1 then
                    chunkProcessor.queuePassScan(map, chunk)
                else
                    chunkProcessor.queueGeneratedChunk(map, x, y)
                end
            end
        end
    end
end

local function onResourceDepleted(event)
    local entity = event.entity
    if entity.valid then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        unregisterResource(entity, map)
    end
end

local function onRobotCliff(event)
    local entity = event.robot
    if entity.valid then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        if (event.item.name == "cliff-explosives") then
            entityForPassScan(map, event.cliff)
        end
    end
end

local onUsedCapsule
do
    -- Temporary query, fully overwritten for each throw; no saved scratch state.
    local cliffQuery = {area = {{x = 0, y = 0}, {x = 0, y = 0}}, type = "cliff"}
    onUsedCapsule = function(event)
        if event.item.name ~= "cliff-explosives" then return end
        local surface = game.players[event.player_index].surface
        local map = universe.maps[surface.index]
        if not map then return end

        local position = event.position
        local x, y = position.x, position.y
        local area = cliffQuery.area
        local leftTop, rightBottom = area[1], area[2]
        leftTop.x, leftTop.y = x - 0.75, y - 0.75
        rightBottom.x, rightBottom.y = x + 0.75, y + 0.75
        local cliffs = surface.find_entities_filtered(cliffQuery)
        for i = 1, #cliffs do
            entityForPassScan(map, cliffs[i])
        end
    end
end

-- Restored from Beta 8 (RampantFixed 1.8.3): a rocket launch raises retribution and gives the AI points
-- on the launch surface. Retribution is per map in 2.0.
local function onRocketLaunch(event)
    local entity = event.rocket_silo or event.rocket
    if entity and entity.valid then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        local points
        if script.active_mods["space-exploration"] then
            map.retribution = map.retribution + 0.1
            points = 500
        else
            map.retribution = map.retribution + 10
            points = 5000
        end
        map.vengenceLimiter = 0
        map.rocketLaunched = (map.rocketLaunched or 0) + 1
        map.points = map.points + points
        if universe.aiPointsPrintGainsToChat then
            game.print(map.surface.name .. ": Очки: +" .. points .. ". [Запуск ракеты] Всего: " .. string.format("%.2f", map.points))
        end
    end
end

local function onTriggerEntityCreated(event)
    local entity = event.entity

    if entity.valid and (entity.name  == "drain-trigger-rampant") then
        local map = universe.maps[entity.surface.index]
        if not map then
            return
        end
        local chunk = getChunkByPosition(map, entity.position)
        if (chunk ~= -1) then
            map.chunkToDrained[chunk] = event.tick + 60
        end
        entity.destroy()
    end
end

local function onGroupFinishedGathering(event)
    local group = event.group
    if not group.valid or (group.force.name ~= "enemy") then
        return
    end
    local map = universe.maps[group.surface.index]
    if not map then
        return
    end
    local squad = universe.groupNumberToSquad[group.unique_id]
    if (not group.is_script_driven) or (squad and not squad.vengence) then
        if (not group.is_script_driven) and (not settings.global["rampantFixed--allowDaytimeNonRampantActions"].value) then
            if (map.state == constants.AI_STATE_PEACEFUL) or (universe.aiNocturnalMode and (group.surface.darkness <= 0.65)) then
                engineGroupHelpers.release(universe, map, group)	-- the helper would stay behind as a lone biter
                group.destroy()
                return
            end
        end
    end

    if squad then
        if squad.onTheWay then
            return
        end
        if squad.learn and (not squad.settlers) and (not squad.undergoundAttack) and aiBrain.active(universe) then
            flyerAI.splitFlight(map, squad)	-- flyers leave the ground squad and act as a flight of their own
        end
        if squad.goal and squad.goal.journalRaid then aiBrain.field.raidPhase(map,squad,squad.goal,game.tick,'gather') end
        if squad.colonySlot then aiBrain.colony.orders.gathered(map,squad,game.tick,aiBrain) end
        if squad.flight then
            -- flights are dispatched at once and never compressed
        elseif (not squad.undergoundAttack) or squad.hasSpiders then
            processCompression(map, squad, getChunkByPosition(map, group.position), true)
        else
            createUndergroudAttack(map, squad)
        end
    elseif group.position and not group.is_script_driven then
        local nonRampantSquad = universe.nonRampantSquads[group.unique_id] or universe.nonRampantCompressedSquads[group.unique_id]
        if nonRampantSquad then
            return
        end
        -- the helper vanilla biter (see on_unit_group_created) is not needed any more; removed before compression,
        -- which could make it the carrier of a pack
        engineGroupHelpers.release(universe, map, group)
        local nonRampantSquad = createSquad(group.position, map, group, false)
        nonRampantSquad.nonRampantSquad = true
        if (#group.members > 70) then
            processCompression(map, nonRampantSquad, getChunkByPosition(map, group.position), false)
        end
        if nonRampantSquad.compressed then
            universe.nonRampantCompressedSquads[group.unique_id] = nonRampantSquad
        else
            universe.nonRampantSquads[group.unique_id] = nonRampantSquad
        end
    end
    -- group can be destroyed after createUndergroudAttack()
    if squad and group.valid and group.is_script_driven and not squad.onTheWay then
        squadDispatch(map, squad)
    end
end

-- debug
        -- 2025/07. AI bug. if no default units then group can't build new base
        -- so, lets create 1 unit when group created + destroy it when group finish gathering
-- Paranoidal: not in the player base and not during the truce; the helper is tracked and removed reliably
-- (libs/EngineGroupHelpers.lua)
local function on_unit_group_created(event)
    local group = event.group
    if not group.valid then
        return
    end
    engineGroupHelpers.noteGroupId(universe, group.unique_id)
    if (group.force.name ~= "enemy") or group.is_script_driven then
        return
    end
    local map = universe.maps[group.surface.index]
    if not map then
        return
    end
    engineGroupHelpers.onGroupCreated(universe, map, group, event.tick,
        settings.global["rampantFixed--allowDaytimeNonRampantActions"].value)
end
------

local function onForceCreated(event)
    upgrade.rebuildActivePlayerForces(universe)
    -- if event.force then
        -- if game.forces["enemy"].is_friend(event.force) then
            -- return
        -- end
        -- if game.forces["enemy"].get_cease_fire(event.force) then
            -- return
        -- end
    -- end
    -- universe.activePlayerForces[#universe.activePlayerForces+1] = event.force.name
end

local function onForceDiplomacyChanged(event)
    if universe.colonySurface then aiBrain.colony.invalidate(universe,game.tick) end
    upgrade.rebuildActivePlayerForces(universe)
    universe.frontRevision = (universe.frontRevision or 0) + 1
    -- local otherForce = event.force
    -- if event.force.name == "enemy" then
        -- otherForce = event.other_force
    -- end
    -- local thisIsEnemyFriend = game.forces["enemy"].is_friend(otherForce)
    -- thisIsEnemyFriend = thisIsEnemyFriend or game.forces["enemy"].get_cease_fire(otherForce)
    -- if thisIsEnemyFriend then
        -- for i=#universe.activePlayerForces,1,-1 do
            -- if (universe.activePlayerForces[i] == otherForce.name) then
                -- tRemove(universe.activePlayerForces, i)
                -- break
            -- end
        -- end
    -- else
        -- local forceFound = false
        -- for i=#universe.activePlayerForces,1,-1 do
            -- if (universe.activePlayerForces[i] == otherForce.name) then
                -- forceFound = true
                -- break
            -- end
        -- end
        -- if not forceFound then
            -- universe.activePlayerForces[#universe.activePlayerForces+1] = otherForce.name
        -- end
    -- end
end

local function onForceMerged(event)
    if universe.colonySurface then aiBrain.colony.invalidate(universe,game.tick) end
    upgrade.rebuildActivePlayerForces(universe)
    universe.frontRevision = (universe.frontRevision or 0) + 1
    -- for i=#universe.activePlayerForces,1,-1 do
        -- if (universe.activePlayerForces[i] == event.source_name) then
            -- tRemove(universe.activePlayerForces, i)
            -- break
        -- end
    -- end
end

local function onSurfaceCreated(event)
    local surface = game.surfaces[event.surface_index]
    if surface and surface.valid and not universe.maps[event.surface_index] and not SURFACE_IGNORED(surface, universe) then
        prepMap(surface)
        local map = universe.maps[event.surface_index]
        if map then
            map.firstStateTick = game.tick
        end
    end
end

local function onSurfaceDeleted(event)
    local surfaceIndex = event.surface_index
    if (universe.mapIterator == surfaceIndex) then
        universe.mapIterator, universe.activeMap = nil, nil
    end
    if (universe.suspendMapsIterator == surfaceIndex) then
        universe.suspendMapsIterator = nil
    end

    if universe.processMapAIIterator == surfaceIndex then universe.processMapAIIterator = nil end
    if universe.colonySurface==surfaceIndex then aiBrain.colony.invalidate(universe,game.tick) end
    local oldMap = universe.maps[surfaceIndex]
    if oldMap then aiBrain.field.forgetMap(oldMap) end
    universe.maps[surfaceIndex] = nil
    --game.print("onSurfaceDeleted: surfaceIndex =".. tostring(surfaceIndex))	-- debug
    -- bases and squads will be deleted by baseUtils.recycleBases and squadAttack.cleanSquads
end

local function onBuilderArrived(event)
    local builder = event.group
    if not (builder and builder.valid) then
        builder = event.unit
        if not (builder and builder.valid and builder.force.name == "enemy") then
            return
        end
    elseif (builder.force.name ~= "enemy") then
        return
    end
    local targetPosition = universe.position
    targetPosition.x = builder.position.x
    targetPosition.y = builder.position.y

    if universe.aiPointsPrintSpendingToChat then
        game.print("Размещено: [gps=" .. targetPosition.x .. "," .. targetPosition.y .. "," .. builder.surface.name .."]")
    end
    builder.surface.create_entity(universe.createBuildCloudQuery)
    local map = universe.maps[builder.surface.index]
    if map then
        local chunk = mapUtils.getChunkByPosition(map, builder.position)
        if chunk and (chunk~=-1) then
            chunk.nextSquadTick = game.tick + 3600*5	-- temporary stop attacks from this chunk
        end
        local group = event.group
        if group and group.valid and group.is_unit_group and not universe.groupNumberToSquad[group.unique_id] then
            local members = {}
            for _, entity in pairs(group.members) do
                if entity.valid and (entity.type == "unit") then
                    members[#members+1] = entity
                end
            end
            if #members > 0 then
                universe.nonRampantBuilders[group] = members
            end
        end
    end
end

local targetDummyArray= {}
targetDummyArray["targetDummyPlasma-rampant"] = true
targetDummyArray["targetDummyFire-rampant"] = true
targetDummyArray["targetDummyPhysical-rampant"] = true
targetDummyArray["targetDummyLaser-rampant"] = true

local protectedAreaUnitsQuery = {
        position = nil,
        radius = 6,
        force = "enemy",
        type={"unit"}
        }

local function onSectorScanned(event)
    local entity = event.radar
    if entity.valid then
        if targetDummyArray[entity.name] then
            -- canceled since 1.5.0
            -- if entity.name == "targetDummyPlasma-rampant" then
                -- protectedAreaUnitsQuery.position = entity.position
                -- local protectedEntities = entity.surface.find_entities_filtered(protectedAreaUnitsQuery)
                -- for i = 1, #protectedEntities do
                    -- local protectedEntity = protectedEntities[i]
                    -- protectedEntity.destructible = false
                    -- universe.protectedUnits[protectedEntity.unit_number] = {entity = protectedEntity, tick = game.tick + 120}
                    -- --game.print("tick:"..game.tick.. " add protection to "..universe.protectedUnits[protectedEntity.unit_number].tick)
                -- end
            -- end
            entity.damage(3000, "neutral")
        elseif hasSpaceAgeMod and biterSupressionType(entity.name) then
            processSupression(entity)
        elseif entity.name == "test-rampant" then
            onEntitySpawned(event)
            entity.damage(1, "neutral")
        end
    end
    return
end

local function processProtectedUnits(tick)
    -- if not universe then
        -- return
    -- end
    for unitNumber, protectionData in pairs(universe.protectedUnits) do
        if not (protectionData.entity and protectionData.entity.valid) then
            universe.protectedUnits[unitNumber] = nil
        elseif protectionData.tick <= tick then
            protectionData.entity.destructible = true
            universe.protectedUnits[unitNumber] = nil
            --game.print("tick:"..game.tick.." remove protection")
        end
    end
end


-- this variables reset after reloading (player can change/disable protecion at startup settings)
-- as practice has shown, local variables do not lead to desynchronization, unless it leads to different results
local unitsProtection = {}
local OP_EfficiencyPercent = settings.startup["rampantFixed--oneshotProtection_efficiency"].value
local LR_EfficiencyPercent = settings.startup["rampantFixed--longRangeImmunity_efficiency"].value
local OP_efficienty = OP_EfficiencyPercent * 0.01
local LR_Efficiency = LR_EfficiencyPercent * 0.01
local LR_DamageKf = 1 - LR_Efficiency
local allowOneshotProtection = settings.startup["rampantFixed--allowOneshotProtection"].value
local allowLongRangeImmunity = settings.startup["rampantFixed--allowLongRangeImmunity"].value

local LR_exceptions = {}
LR_exceptions["fluid-turret"] = true
LR_exceptions["artillery-turret"] = true
LR_exceptions["artillery-wagon"] = true
local LR_exceptions_DamageKf = 0.5


local function fillAndReturnUnitProtections(entity)
    local name = entity.name
    local cached = unitsProtection[name]
    if cached then return cached end

    local result = {}
    local resistances = entity.prototype.resistances
    if resistances then
        -- Keep the tolerance and the thresholds; other mods can assign these damage resistances too.
        local lr = resistances["rampant-longRangeImmunity"]
        if lr and lr.percent and math.floor(100 * lr.percent + 0.1) == LR_EfficiencyPercent and lr.decrease > 10 then
            result.longRangeImmunity = lr.decrease
        end
        local op = resistances["rampant-overdamageProtection"]
        if op and op.percent and math.floor(100 * op.percent + 0.1) == OP_EfficiencyPercent and op.decrease > 5 then
            result.overdamageProtection = op.decrease
        end
    end
    unitsProtection[name] = result
    return result
end

local function onEntityDamaged(event)
    local entity, cause = event.entity, event.cause
    local damage = event.final_damage_amount
    if not (entity and entity.valid and entity.unit_number and damage > 0 and cause and cause ~= entity) then return end

    local protection = fillAndReturnUnitProtections(entity)
    if allowLongRangeImmunity and protection.longRangeImmunity and cause.valid then
        if LR_exceptions[cause.type] then
            damage = damage * LR_exceptions_DamageKf
        else
            local target, source = entity.position, cause.position
            if mathUtils.euclideanDistancePoints(target.x, target.y, source.x, source.y) > protection.longRangeImmunity then
                damage = damage * LR_DamageKf
            end
        end
    end
    local original = event.original_damage_amount
    local cap = protection.overdamageProtection
    if allowOneshotProtection and cap and original > OVERDAMAGEPROTECTION_THRESHOLD
            and original >= damage and original > cap then
        damage = damage - (damage - cap * (damage / original)) * OP_efficienty
    end
    if damage ~= event.final_damage_amount then
        -- Correct only this hit. Filtered-out damage and healing can happen between events.
        local before = math.min(entity.max_health, event.final_health + event.final_damage_amount)
        entity.health = before - damage
    end
end

local entityDamagedFilters = {
    {filter="type", type="unit"},
    {mode = "and", invert = true, filter="damage-type", type ="fire"},
    {mode = "and", invert = true, filter="damage-type", type ="acid"},
    {mode = "or", filter="original-damage-amount", value = 200, comparison = ">"},
    {mode = "or", filter="type", type="spider-unit"},
    {mode = "or", filter="type", type="segmented-unit"},
    }

-- onEntityDamaged only acts for the damage protections of the enemies (startup settings).
-- Paranoidal: while champions (libs/Champions.lua) are alive the handler also gets damage of their prototypes. These are
-- champion copies of the units (prototypes/ChampionUnits.lua), so ordinary units do not reach Lua; champions spawned
-- before the copies existed keep the ordinary prototype until they die. Rampant's own filter is then checked in Lua
-- ("and" binds stronger than "or": a unit hit by neither fire nor acid, any hit above 200, spider and segmented units)
-- so ordinary units of such a prototype are not affected.
local rampantDamageActive = false

local function passesRampantDamageFilter(event)
    local entityType = event.entity.type
    if (entityType == "spider-unit") or (entityType == "segmented-unit") then
        return true
    end
    if event.original_damage_amount > 200 then
        return true
    end
    if entityType == "unit" then
        local damageName = event.damage_type.name
        return (damageName ~= "fire") and (damageName ~= "acid")
    end
    return false
end

local function onEntityDamagedWithChampions(event)
    local entity = event.entity
    if not (entity and entity.valid) then
        return
    end
    if universe.safeBuildings and event.final_health <= 0 and event.force and event.force.name == "enemy"
            and universe.maps[entity.surface.index] and universe.activePlayerForceSet
            and universe.activePlayerForceSet[entity.force.name] and entityIsImmortal(entity) then
        -- Restore the original entity before the engine kills it. This retains
        -- quality, wiring, train associations, and circuit configuration.
        entity.health = entity.max_health
        entity.destructible = false
        return
    end
    local record = champions.recordOf(universe, entity)
    if record then
        if not record.died then
            champions.onDamaged(universe, event, record)
        end
        return
    end
    if rampantDamageActive and passesRampantDamageFilter(event) then
        onEntityDamaged(event)
    end
end

local function onPostEntityDied(event)
    champions.onPostDied(universe, event)
end

-- The state is derived from settings and storage, so on_load restores the same registration on every peer.
updateEntityDamagedHandler = function()
    rampantDamageActive = allowOneshotProtection or allowLongRangeImmunity
    local championNames = champions.trackedNames(universe)
    local filters = {}
    if rampantDamageActive then
        for i = 1, #entityDamagedFilters do filters[i] = entityDamagedFilters[i] end
    end
    for _, name in ipairs(championNames or {}) do
        filters[#filters + 1] = {mode = "or", filter = "name", name = name}
    end
    if universe and universe.safeBuildings then
        local function addSafe(filter)
            filters[#filters + 1] = filter
            filters[#filters + 1] = {mode = "and", filter = "final-health", comparison = "<=", value = 0}
        end
        -- Do not feed old saved prototype names such as curved-rail to the
        -- engine as type filters. The rail family predicates include elevated rails.
        addSafe({mode = "or", filter = "type", type = "electric-pole"})
        local safe = universe.safeEntities or {}
        if safe["straight-rail"] then
            addSafe({mode = "or", filter = "rail"})
            addSafe({mode = "or", filter = "rail-signal"})
            for _, id in ipairs({"train-stop", "rail-ramp", "rail-support"}) do
                addSafe({mode = "or", filter = "type", type = id})
            end
        end
        if safe.lamp then addSafe({mode = "or", filter = "type", type = "lamp"}) end
    end
    script.on_event(defines.events.on_entity_damaged, #filters > 0 and onEntityDamagedWithChampions or nil,
        #filters > 0 and filters or nil)
    if championNames then
        script.on_event(defines.events.on_post_entity_died, onPostEntityDied, {{filter = "type", type = "unit"}})
    else
        script.on_event(defines.events.on_post_entity_died, nil)
    end
end
champions.onTrackedChanged = updateEntityDamagedHandler

local function onSegmentedEntityDamaged(event)
    demolisherUtils.onSegmentedEntityDamaged(event)
end

local function processPlanetAISettings()
    for planetName ,planetAISetting in pairs(universe.planetAISettings) do
        if planetAISetting.changed then
            if not (planetName == "others") then
                local surface = game.surfaces[planetName]
                if surface and (not constants.isExcludedSurface(surface.name)) then
                    universe.surfaceIgnoringSet[surface.index] = nil
                    if (planetAISetting.AI == 1) then
                        if universe.maps[surface.index] then
                            onSurfaceDeleted({surface_index = surface.index})
                            -- game.print({"description.rampantFixed--AI_PlanetOff", planetName})	-- debug
                        end
                    else
                        if not universe.maps[surface.index] then
                            onSurfaceCreated({surface_index = surface.index})
                            local map = universe.maps[surface.index]
                            if map then
                                map.firstStateTick = 0		-- prevent cheating by on/off AI
                                map.truceEndTick = 0
                            end
                            -- game.print({"description.rampantFixed--AI_PlanetOn", planetName})	-- debug
                        end
                    end

                end
                planetAISetting.changed = false
            end
        end
    end

    local planetAISetting = universe.planetAISettings.others
    if planetAISetting and planetAISetting.changed then
        for _,surface in pairs(game.surfaces) do
            if (not constants.isExcludedSurface(surface.name)) and not universe.planetAISettings[surface.name] then
                if (planetAISetting.AI == 1) then
                    if universe.maps[surface.index] then
                        onSurfaceDeleted({surface_index = surface.index})
                        -- game.print({"description.rampantFixed--AI_PlanetOff", surface.name})
                    end
                else
                    if not universe.maps[surface.index] then
                        onSurfaceCreated({surface_index = surface.index})
                        -- game.print({"description.rampantFixed--AI_PlanetOn", surface.name})
                    end
                end
            end
        end
        planetAISetting.changed = false
    end
end

local function processNewSurfaceStasus(universe)
    if not universe.newSurfaceStasus then
        return
    end
    for surface_index, newStasus in pairs (universe.newSurfaceStasus) do
        if newStasus == "create" then
            if not universe.maps[surface_index] then
                onSurfaceCreated({surface_index = surface_index})
            end
        elseif newStasus == "delete" then
            if universe.maps[surface_index] then
                onSurfaceDeleted({surface_index = surface_index})
            end
        end
    end
    universe.newSurfaceStasus = nil
end


local function showNewgameMessages()
    -- game.print({"description.rampantFixed--enableShootingAlerts"})
    -- if universe.NEW_ENEMIES then
        -- game.print({"description.rampantFixed--EnemySettings1_1_10"})
    -- end
end


-- hooks
-- demolisher triggers (Space Age); registered only with Space Age
local function onScriptTriggerEffect(event)
    if (event.effect_id == "feed-the-demolisher-rampant") and event.target_entity and event.target_entity.valid then
        demolisherUtils.feedDemolisher(event.target_entity, event.cause_entity, event.surface_index)
    elseif (event.effect_id == "fear-demolisher-rampant") then
        demolisherUtils.fearDemolishers(event.surface_index)
    end
end

local function nextTickMap(maps, cursor)
    local index, map = next(maps, cursor)
    local firstIndex, firstMap
    if not index then
        firstIndex, firstMap = next(maps)
        index, map = firstIndex, firstMap
    end
    local start = index
    for scanned = 1, 1001 do
        if not map or not map.suspended or map.surface.name == "nauvis" then
            return index, map
        end
        -- Keep the old scan limit and fallback when no eligible map was found.
        if scanned == 1001 then return firstIndex or index, firstMap or map end
        index, map = next(maps, index)
        if not index then
            firstIndex, firstMap = next(maps)
            index, map = firstIndex, firstMap
        end
        if index == start then return firstIndex, firstMap end
    end
end

script.on_event(defines.events.on_tick,
                function (event)
                    local gameRef = game
                    local tick = event.tick
                    local pick = tick % 8
                    local pick60 = tick % 60
                    ---------
                    if tick == 1 then
                        showNewgameMessages()
                    end
                    -- behaviour settings cache (also for saves loaded without a configuration change)
                    if universe.aiBehaviorVersion ~= aiBrain.BEHAVIOR_VERSION then
                        aiBrain.refreshSettings(universe)
                    end
                    if not universe.paranoidalDiplomacyCache then
                        upgrade.rebuildActivePlayerForces(universe)
                    end
                    ---------
                    removeOneTickImmunity(universe, tick)
                    processProtectedUnits(tick)

                    local map = universe.activeMap
                    if (not map) or map.suspended or (universe.processedChunks > #map.processQueue) then
                        universe.mapIterator, map = nextTickMap(universe.maps, universe.mapIterator)
                        universe.processedChunks = 0
                        universe.activeMap = map
                    end
                    if not map then
                        if universe.mapIterator then
                            universe.maps[universe.mapIterator] = nil
                            universe.mapIterator = nil
                        end
                        processPendingChunks(universe, tick)
                        processScanChunks(universe)
                        processDecompressQueue(universe)
                        universe.processedChunks = universe.processedChunks + PROCESS_QUEUE_SIZE
                        return
                    end


                    if (pick == 0) then
                        processPendingChunks(universe, tick)
                        processScanChunks(universe)
                        universe.processedChunks = universe.processedChunks + PROCESS_QUEUE_SIZE
                        if universe.NEW_ENEMIES then
                            recycleBases(universe, tick)
                        end
                        chunkProcessor.indexExistingChunks(map, tick)
                        cleanUpMapTables(map, tick)
                    elseif (pick == 1) then
                        if (tick % 16) == 1 then	-- every 16 ticks; hunting chances are rescaled in MapProcessor
                            processPlayers(gameRef.connected_players, universe, tick)
                        end
                    elseif (pick == 2) then
                        processMap(map, tick)
                    elseif (pick == 3) then
                        processStaticMap(map)
                        disperseVictoryScent(map)
                        processVengence(map)
                     elseif (pick == 4) then
                        -- every 16 ticks (was 8): resources change slowly, the scan cost as much as the pheromone pass
                        if (tick % 16) == 4 then
                            scanResourceMap(map, tick)
                        end
                    elseif (pick == 5) then
                        scanEnemyMap(map, tick)
                        processSpawners(map, tick)
                    elseif (pick == 6) then
                        scanPlayerMap(map, tick)
                        processNests(map, tick)
                    elseif (pick == 7) then
                        processGrowingBases(universe, tick)
                    end

                    if pick60 == 0 then
                        processMapAIs(universe, tick)
                        if universe.colonyMind then aiBrain.colony.step(universe, tick, aiBrain) end
                    end
                    if pick60 == 30 then
                        aiBrain.seedTargets(universe)		-- once per map: targets from the known player chunks
                    end
                    local pick600 = tick % 600
                    if (pick600 == 151) or (pick600 == 451) then
                        flyerAI.plan(universe, tick)			-- independent flights
                    elseif pick600 == 307 then
                        heavyTactics.periodic(universe, tick)	-- trains, heat map, pincer waves
                    end

                    if pick~=5 then
                        processPendingMutations(universe)
                    end
                    processActiveNests(universe, tick)
                    processDecompressQueue(universe)
                    processSquads(universe)
        end
)
script.on_nth_tick(30000,
    function()
        if universe then
            local evo = game.forces.enemy.get_evolution_factor()
            if settings.startup["rampantFixed--JuggernautEnemy"].value and (not universe.JuggernautAlertShown) and (evo > 0.75) and (evo < 0.82)
                and not peacefulMap.active() then
                universe.JuggernautAlertShown = true
                game.print({"description.rampantFixed--JuggernautAlert"})
            end
            baseUtils.setRandomBaseToMutate(universe)
        end
    end
)

script.on_nth_tick(5000,
    function()
        if universe then
            suspendClearedMaps(universe, game.tick)
            if hasSpaceAgeMod then
                demolisherUtils.processDemolishers()
            end
            ---
            if universe.nonRampantSquads then
                for i, squad in pairs(universe.nonRampantSquads) do
                    if not (squad.group and squad.group.valid) then
                        universe.nonRampantSquads[i] = nil
                    end
                end
            end
        end
    end
)

script.on_nth_tick(300,
    function()
        if universe then
            engineGroupHelpers.sweep(universe, game.tick)	-- helpers of vanished or overlong engine groups
            processPlanetAISettings()
            processNewSurfaceStasus(universe)
            -----------
            if storage.showAISettingsForPlayer and game.tick >= 300 and #game.players > 0 then
                storage.showAISettingsForPlayer = nil
                for _, player in pairs(game.players) do
                    if (player.admin or in_debug_list(player))
                        and settings.get_player_settings(player)["rampantFixed--showPlanetAISettings"].value then
                        GUI_Elements.openPlanetAISettings(player.index, true)
                    end
                end
            end
            -----------

            if hasSpaceAgeMod then
                demolisherUtils.processDemolisherTriggers()
            end
        end
    end
)
--- copressed and underground squads
script.on_nth_tick(60,
    function()
        if universe then
            if universe.nonRampantCompressedSquads then
                nonRampantCompressedSquads(universe)
            end
            champions.update(universe, game.tick)	-- champions and hour bosses: spawn timers, retreat, regeneration
        end
    end
)

script.on_nth_tick(30,
    function()
        if universe then
            undergroundAttack.processUndergroundSquads(universe)
            superHives.update(universe, game.tick)	-- super-hives: heart of the nest, dead records
        end
    end
)
--------------
script.on_nth_tick(252,
    function()
        if universe and (game.tick > 0) then
            processNonRampantBuilders(universe, game.tick)
            processBuilders(universe, game.tick)
        end
    end
)

-- Paranoidal: one warning per game shortly before the first flyers and one when they can appear.
-- Earliest flyer evolution: hive table start of the first flyer level (prototypes/SwarmUtils.lua
-- unitSetToHiveProbabilityTable), never below 10% (FLYER_MIN_EVOLUTION there, flyerAI.MIN_EVOLUTION here).
local FLYER_HIVE_TIER_START = { 0, 0, 0.15, 0.27, 0.38, 0.47, 0.65, 0.74, 0.80, 0.85 }
local FLYER_WARNING_LEAD = 0.01

local function flyerAlertEvolution()
    if not settings.startup["rampantFixed--flyers"].value then
        return nil
    end
    local tier = settings.startup["rampantFixed--flyersFirstTier"].value
    return math.max(flyerAI.MIN_EVOLUTION, FLYER_HIVE_TIER_START[tier] or 0)
end

-- saves already past the threshold get no late alert
local function initFlyerAlerts()
    if universe.flyerAlertStage ~= nil then
        return
    end
    local alertEvo = flyerAlertEvolution()
    if alertEvo and (game.forces.enemy.get_evolution_factor() >= alertEvo) then
        universe.flyerAlertStage = 2
    else
        universe.flyerAlertStage = 0
    end
end

local function checkFlyerAlerts()
    -- Paranoidal: no flyer warnings on a peaceful map (libs/PeacefulMap); the stage waits, as if evolution had not grown
    if peacefulMap.active() then
        return
    end
    local stage = universe.flyerAlertStage or 0
    if stage >= 2 then
        return
    end
    local alertEvo = flyerAlertEvolution()
    if not alertEvo then
        return
    end
    local evo = game.forces.enemy.get_evolution_factor()
    if evo >= alertEvo then
        universe.flyerAlertStage = 2
        game.print({"description.rampantFixed--flyersAlert", math.floor(alertEvo * 100 + 0.5)})
    elseif (stage < 1) and (evo >= alertEvo - FLYER_WARNING_LEAD) then
        universe.flyerAlertStage = 1
        game.print({"description.rampantFixed--flyersWarning", math.floor((alertEvo - FLYER_WARNING_LEAD) * 100 + 0.5)})
    end
end

script.on_nth_tick(3600,
    function()
        if universe then
            checkFlyerAlerts()
            for _, map in pairs(universe.maps) do
                if map and (not map.suspended) and map.surface and map.surface.valid then
                    undergroundAttack.updateUndergroundAttackProbability(map)
                    map.buildingsLvl = baseUtils.evoToBuildingLvl(game.forces.enemy.get_evolution_factor(map.surface))
                end
            end
            ---------------
            mapProcessor.showGrowingCloud(universe)
        end
    end
)

script.on_nth_tick(36000,
    function()
        squadCompression.checkCompressedUnitsList(universe)
    end
)

local function on_gui_click(event)
    local savedPlanetSettings = event.element and event.element.valid
        and event.element.name == "rampantFixed--button_planetAISettings_ok"
    GUI_Elements.on_gui_click(event)
    if savedPlanetSettings then
        for _, map in pairs(universe.maps) do aiBrain.field.syncTruce(map, game.tick) end
    end
    return
end

-- Paranoidal: the Nauvis truce evolution threshold lives in two places: the map setting
-- "rampantFixed--nauvisMinEvo" and the planet AI window (RFx). Keep them equal.
local NAUVIS_MIN_EVO_SETTING = "rampantFixed--nauvisMinEvo"

local function getNauvisAISetting()
    local u = storage.universe
    return u and u.planetAISettings and u.planetAISettings.nauvis
end

local function applyNauvisMinEvoSetting()
    local nauvis = getNauvisAISetting()
    if nauvis then
        nauvis.minEvo = settings.global[NAUVIS_MIN_EVO_SETTING].value
        local surface = game.surfaces.nauvis
        local map = surface and universe.maps[surface.index]
        if map then aiBrain.field.syncTruce(map, game.tick) end
    end
end

local function syncNauvisMinEvoToSetting()
    local nauvis = getNauvisAISetting()
    if nauvis and (type(nauvis.minEvo) == "number") then
        local value = math.max(0, math.min(100, math.floor(nauvis.minEvo)))
        if settings.global[NAUVIS_MIN_EVO_SETTING].value ~= value then
            settings.global[NAUVIS_MIN_EVO_SETTING] = {value = value}
        end
    end
end

local function onModSettingsChange(event)

    if not isRampantSetting(event.setting) then
        return
    end

    if event.setting == aiBrain.colony.SETTING or event.setting == aiBrain.colony.COMMAND then
        aiBrain.colony.configure(universe, settings.global[aiBrain.colony.SETTING].value, settings.global[aiBrain.colony.COMMAND].value)
        return
    end

    if event.setting == champions.SETTING then
        champions.onSettingsChanged(universe)
        return
    end

    if event.setting == NAUVIS_MIN_EVO_SETTING then
        applyNauvisMinEvoSetting()
        return
    end

    chainVengenceCoefficient = nil
    aiBrain.refreshSettings(universe)

    -- game.print("onModSettingsChange() processing for Rampant")

    upgrade.compareTable(universe,
                         "safeBuildings",
                         settings.global["rampantFixed--safeBuildings"].value)
    ------- curved rails
    upgrade.compareTable(universe.safeEntities,
                         "curved-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "legacy-curved-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "curved-rail-a",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "curved-rail-b",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)

    ------- elevated rails
    upgrade.compareTable(universe.safeEntities,
                         "rail-ramp",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)

    upgrade.compareTable(universe.safeEntities,
                         "elevated-straight-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "elevated-half-diagonal-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "elevated-curved-rail-a",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "elevated-curved-rail-b",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "rail-support",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    -------------------
    upgrade.compareTable(universe.safeEntities,
                         "straight-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)

    upgrade.compareTable(universe.safeEntities,
                         "half-diagonal-rail",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)

    -------------------
    upgrade.compareTable(universe.safeEntities,
                         "rail-signal",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "rail-chain-signal",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "train-stop",
                         settings.global["rampantFixed--safeBuildings-straightRail"].value)
    upgrade.compareTable(universe.safeEntities,
                         "lamp",
                         settings.global["rampantFixed--safeBuildings-lamps"].value)

    -- Paranoidal: big electric poles by tier (safeRules); the old per-name entries are not used any more.
    universe.safeBigPoleMinTier =
        safeRules.BIG_POLE_MIN_SAFE_TIER[settings.global["rampantFixed--safeBuildings-bigElectricPoles"].value] or 5
    for _, oldName in pairs({"big-electric-pole", "big-electric-pole-2", "big-electric-pole-3", "big-electric-pole-4",
                             "lighted-big-electric-pole", "lighted-big-electric-pole-2",
                             "lighted-big-electric-pole-3", "lighted-big-electric-pole-4"}) do
        universe.safeEntities[oldName] = nil
    end

    upgrade.compareTable(universe,
                         "aiDifficulty",
                         settings.global["rampantFixed--aiDifficulty"].value)
    upgrade.compareTable(universe,
                         "raidAIToggle",
                         settings.global["rampantFixed--raidAIToggle"].value)
    upgrade.compareTable(universe,
                         "siegeAIToggle",
                         settings.global["rampantFixed--siegeAIToggle"].value)

    universe.undergroundAttack = settings.global["rampantFixed--undergroundAttack"].value

    upgrade.compareTable(universe,
                         "demolisherAttack_AdditionalTime",
                         settings.global["rampantFixed--demolisherAttack_AdditionalTime"].value)

    upgrade.compareTable(universe,
                         "attackPlayerThreshold",
                         settings.global["rampantFixed--attackPlayerThreshold"].value)
    upgrade.compareTable(universe,
                         "attackUsePlayer",
                         settings.global["rampantFixed--attackWaveGenerationUsePlayerProximity"].value)

    upgrade.compareTable(universe,
                         "attackWaveMaxSize",
                         settings.global["rampantFixed--attackWaveMaxSize"].value)
    upgrade.compareTable(universe,
                         "agressiveStart",
                         settings.global["rampantFixed--agressiveStart"].value)
    upgrade.compareTable(universe,
                         "attackWaveMaxSizeEvoPercent",
                         settings.global["rampantFixed--attackWaveMaxSizeEvoPercent"].value)
    upgrade.compareTable(universe,
                         "aiNocturnalMode",
                         settings.global["rampantFixed--permanentNocturnal"].value)
    upgrade.compareTable(universe,
                         "aiPointsScaler",
                         settings.global["rampantFixed--aiPointsScaler"].value)

    universe.aiPointsPrintGainsToChat = settings.global["rampantFixed--aiPointsPrintGainsToChat"].value
    universe.aiPointsPrintSpendingToChat = settings.global["rampantFixed--aiPointsPrintSpendingToChat"].value

    universe.enabledMigration = universe.expansion and settings.global["rampantFixed--enableMigration"].value
    universe.printAIStateChanges = settings.global["rampantFixed--printAIStateChanges"].value
    universe.debugTemperament = settings.global["rampantFixed--debugTemperament"].value

    upgrade.compareTable(universe,
                         "AI_MAX_SQUAD_COUNT",
                         settings.global["rampantFixed--maxNumberOfSquads"].value)
    upgrade.compareTable(universe,
                         "AI_MAX_BUILDER_COUNT",
                         settings.global["rampantFixed--maxNumberOfBuilders"].value)

    for playerIndex, player in pairs(game.players) do
        local player_settings = settings.get_player_settings(player)
        if player.admin or in_debug_list(player) then
            if player_settings["rampantFixed--showAdminMenu"].value then
                GUI_Elements.create_disableAdminMenuButton(player, true)
            else
                GUI_Elements.create_disableAdminMenuButton(player, false)
            end

            if player_settings["rampantFixed--showPlanetAISettings"].value then
                GUI_Elements.openPlanetAISettings(player.index)
            end
        end
    end

    if event.setting and string.find(event.setting, "rampantFixed--safeBuildings", 1, true) then
        updateEntityDamagedHandler()
    end
    return true
end

local function onConfigChanged()
    local version = upgrade.attempt(universe)
    if version then
        if not universe then
            universe = storage.universe
        end
    end

    onModSettingsChange({setting="rampantFixed--"})

    upgrade.compareTable(universe,
                         "ENEMY_VARIATIONS",
                         settings.startup["rampantFixed--newEnemyVariations"].value)
    upgrade.compareTable(universe,
                         "NEW_ENEMIES",
                         settings.startup["rampantFixed--newEnemies"].value)

    upgrade.rebuildActivePlayerForces(universe)

    if universe.NEW_ENEMIES then
        rebuildNativeTables(universe)
        if not universe["NEW_ENEMIES_SIDE"] then
            setNewEnemySide()
        elseif (universe["NEW_ENEMIES_SIDE"] ~= settings.startup["rampantFixed--newEnemiesSide"].value)
            or (universe["ALLOW_OTHER_ENEMIES"] ~= settings.startup["rampantFixed--allowOtherEnemies"].value)
            then
            game.print({"description.rampantFixed--NEW_ENEMIES_SIDE_ignored"})
        end
    else
        universe.buildingHiveTypeLookup = {}
        universe.buildingHiveTypeLookup["biter-spawner"] = "biter-spawner"
        universe.buildingHiveTypeLookup["spitter-spawner"] = "spitter-spawner"
        universe.buildingHiveTypeLookup["small-worm-turret"] = "turret"
        universe.buildingHiveTypeLookup["medium-worm-turret"] = "turret"
        universe.buildingHiveTypeLookup["big-worm-turret"] = "turret"
        universe.buildingHiveTypeLookup["behemoth-worm-turret"] = "turret"
    end

    for _,surface in pairs(game.surfaces) do
        if not universe.maps then
            universe.maps = {}
        end
        if (not universe.maps[surface.index]) and (not SURFACE_IGNORED(surface, universe)) then
            prepMap(surface)
        end
    end

    -- Paranoidal: bases above the tier by evolution (and distance) are brought down to it (rampantFixed--tierByEvolutionOnly)
    baseUtils.lowerTiersToEvolution(universe)

    -- Paranoidal: safe big poles and lamps placed before the neighbour rule follow it (once per save)
    safeRules.unprotectExistingWalls()

    initFlyerAlerts()

    updateEntityDamagedHandler()
    champions.onSettingsChanged(universe)
end

-- Before 9.3.0 the state belonged to RampantFixed. When removed, Factorio hands it over via
-- migrates_from. If RampantFixed remains enabled as the save bridge, take its state through the existing interface.
local LEGACY_BRIDGE = "RampantFixed-save-bridge"

local function takeOverLegacyState()
    local migrated = storage._migrated
    local legacy = migrated and migrated.RampantFixed
    local engineTransfer = (type(legacy) == "table") and (type(legacy.universe) == "table")
    if not engineTransfer then
        local bridge = remote.interfaces[LEGACY_BRIDGE]
        if not (bridge and bridge.take) then return false end
        legacy = remote.call(LEGACY_BRIDGE, "take")
        if (type(legacy) ~= "table") or (type(legacy.universe) ~= "table") then return false end
    end

    for key, value in pairs(legacy) do
        if key ~= "_migrated" then storage[key] = value end
    end
    if engineTransfer then
        migrated.RampantFixed = nil
        storage.releaseLegacyBridge = nil
    else
        -- The bridge's storage is not writable before its load completes.
        storage.releaseLegacyBridge = true
    end
    log("Paranoidal-Rampant: the Rampant state of RampantFixed is taken over (storage.version " ..
        tostring(storage.version) .. ")")
    return true, engineTransfer
end

local function releaseLegacyBridge()
    if not storage.releaseLegacyBridge then
        return
    end
    storage.releaseLegacyBridge = nil
    local bridge = remote.interfaces[LEGACY_BRIDGE]
    if bridge and bridge.release then
        remote.call(LEGACY_BRIDGE, "release")
    end
end

local function onInit()
    local tookOver, engineTransfer = takeOverLegacyState()
    if tookOver then
        universe = storage.universe
        if engineTransfer then GUI_Elements.clearMigratedLegacyGui() end
        hookEvents()
        updateEntityDamagedHandler()
        return
    end
    storage.universe = {}
    hookEvents()
    onConfigChanged()
    setNewEnemySide()
    applyNauvisMinEvoSetting()

end

script.on_event(defines.events.on_surface_deleted, onSurfaceDeleted)
script.on_event(defines.events.on_surface_cleared, function(event)
    onSurfaceDeleted(event)
    onSurfaceCreated(event)
end)
script.on_event(defines.events.on_surface_created, onSurfaceCreated)

require("ai-version").bind(onInit, onLoad)
script.on_event(defines.events.on_runtime_mod_setting_changed, onModSettingsChange)
script.on_configuration_changed(function(data)
    releaseLegacyBridge()
    onConfigChanged(data)
    syncNauvisMinEvoToSetting()
end)

script.on_event(defines.events.on_resource_depleted, onResourceDepleted)
script.on_event({defines.events.on_player_built_tile,
                 defines.events.on_robot_built_tile,
                 defines.events.script_raised_set_tiles}, onSurfaceTileChange)

script.on_event(defines.events.on_player_used_capsule, onUsedCapsule)

script.on_event(defines.events.on_trigger_created_entity, onTriggerEntityCreated)

script.on_event(defines.events.on_pre_robot_exploded_cliff, onRobotCliff)

script.on_event(defines.events.on_biter_base_built, onEnemyBaseBuild)
script.on_event({defines.events.on_player_mined_entity,
                 defines.events.on_robot_mined_entity}, onMine)

-- Keep resources, every pheromone producer and every type handled by safeBuildings.
-- Build this union from Constants so later additions to building scores are not silently filtered out.
local buildFilters = {{filter = "type", type = "resource"}, {filter = "type", type = "electric-pole"},
    {filter = "type", type = "lamp"}, {filter = "rail"}, {filter = "rail-signal"},
    {filter = "type", type = "rail-support"}, {filter = "type", type = "train-stop"}}
for entityType in pairs(constants.BUILDING_PHEROMONES) do
    buildFilters[#buildFilters + 1] = {filter = "type", type = entityType}
end
for _, eventId in ipairs({defines.events.on_built_entity,
                         defines.events.on_robot_built_entity,
                         defines.events.script_raised_built,
                         defines.events.script_raised_revive}) do
    script.on_event(eventId, onBuild, buildFilters)
end


script.on_event(defines.events.on_rocket_launched, onRocketLaunch)
-- onDeath ignores neutral entities except the named cliff. Do not exclude trees
-- by type: a non-neutral tree can still affect artillery/victory accounting.
script.on_event(defines.events.on_entity_died, onDeath, {
    {filter = "force", force = "neutral", invert = true},
    {filter = "name", name = "cliff"},
})
-- script_raised_destroy has no force filter in Factorio 2.0; retain its Lua guard.
script.on_event(defines.events.script_raised_destroy, onDeath)
script.on_event(defines.events.on_chunk_generated, onChunkGenerated)
script.on_event(defines.events.on_chunk_deleted, onChunkDeleted)
script.on_event(defines.events.on_force_created, onForceCreated)
script.on_event(defines.events.on_forces_merged, onForceMerged)
script.on_event(defines.events.on_force_cease_fire_changed, onForceDiplomacyChanged)
script.on_event(defines.events.on_force_friends_changed, onForceDiplomacyChanged)
script.on_event({defines.events.on_train_created, defines.events.on_train_changed_state,
                 defines.events.on_player_driving_changed_state}, function(event)
    aiBrain.heavy.observeTrain(universe, event)
end)

script.on_event(defines.events.on_unit_group_finished_gathering, onGroupFinishedGathering)

script.on_event(defines.events.on_build_base_arrived, onBuilderArrived)

-- Only Rampant's own radar-type entities need on_sector_scanned; the player's radars are filtered out
-- in the engine. Names are checked against prototypes so the filter never references a missing entity.
local sectorScannedFilters = {}
local sectorFiltersBuilt = pcall(function()
    for _, name in pairs({"targetDummyPlasma-rampant", "targetDummyFire-rampant", "targetDummyPhysical-rampant",
                         "targetDummyLaser-rampant", "test-rampant",
                         "biterSupressor1-rampant", "biterSupressor2-rampant", "biterSupressor3-rampant"}) do
        if prototypes.entity[name] then
            sectorScannedFilters[#sectorScannedFilters + 1] = {filter = "name", name = name}
        end
    end
end)
if not sectorFiltersBuilt then
    script.on_event(defines.events.on_sector_scanned, onSectorScanned)	-- prototypes unavailable: old behaviour
elseif #sectorScannedFilters > 0 then
    script.on_event(defines.events.on_sector_scanned, onSectorScanned, sectorScannedFilters)
end
if hasSpaceAgeMod then
    script.on_event(defines.events.on_script_trigger_effect, onScriptTriggerEffect)
end

-- on_entity_damaged is registered by updateEntityDamagedHandler (on_init, on_load, on_configuration_changed, champions)

script.on_event(defines.events.on_segmented_unit_damaged, onSegmentedEntityDamaged)

script.on_event(defines.events.on_gui_click, on_gui_click)

script.on_event(defines.events.on_unit_group_created, on_unit_group_created)	-- debug!!


local function player_command(handler)
    return function(event)
        if event.player_index then return handler(event) end
        local message = '/' .. event.name .. ': запустите команду от имени игрока в игре.'
        localised_print(message)
        rcon.print(message)
    end
end

commands.add_command('rampantSetSurfaces', "", player_command(GUI_Elements.setSurfaces))

local function rampantSetAIState(event)
    local player = event.player_index and game.get_player(event.player_index)
    local surface = player and player.surface or (not event.player_index and game.surfaces.nauvis)
    local emit = player and game.print or localised_print
    local map = surface and universe.maps[surface.index]
    if not map then
        emit("Rampant: поверхность не управляется модом.")
        return
    end

    emit(map.surface.name .. ": состояние ИИ — " .. chatNames.state(map.state))

    if event.parameter then
        local target = tonumber(event.parameter)

        if (target == nil) then
            emit("недопустимый параметр")
            return
        end

        if (target ~= constants.AI_STATE_PEACEFUL
            and target ~= constants.AI_STATE_AGGRESSIVE
            and target ~= constants.AI_STATE_RAIDING
            and target ~= constants.AI_STATE_MIGRATING
            and target ~= constants.AI_STATE_SIEGE
            and target ~= constants.AI_STATE_ONSLAUGHT
            and target ~= constants.AI_STATE_GROWING
            ) then
            emit(target .. " не является допустимым состоянием")
            return
        else

            map.state = target
            if map.state == constants.AI_STATE_GROWING then
                aiPlanning.updateBasesToGrow(map, game.tick, false)
            end
            emit(map.surface.name .. ": состояние ИИ изменено на «" .. chatNames.state(map.state) .. "»")
        end
    end
end

commands.add_command('rampantSetAIState', "", rampantSetAIState)

-- what the AI has learned on the player's surface (tactic values, streaks, targets)
local function rampantAIReport(event)
    local player = event.player_index and game.get_player(event.player_index)
    if event.player_index and not player then return end
    local parameter = event.parameter and event.parameter:match("^%s*(.-)%s*$")
    local surface = player and player.surface or (parameter and game.surfaces[parameter])
    local emit = player and player.print or localised_print
    local map = surface and universe.maps[surface.index]
    if not map then
        emit({"rampant-fronts.report-surface"})
        return
    end
    emit({"rampant-colony.engine-legacy"})
    if universe.classicAI then emit({"rampant-fronts.report-classic"}) end
    emit("ИИ Rampant включён на " .. map.surface.name .. ", состояние " .. chatNames.state(map.state)
        .. ", тяжёлые модели " .. tostring(universe.heavyAI ~= false))
    for _, line in ipairs(aiBrain.report(map)) do emit(line) end
    local hives = superHives.report(universe, surface.index)
    local line = "Super-hives: " .. #hives .. " (limit now "
        .. superHives.limit(game.forces.enemy.get_evolution_factor(surface)) .. ")"
    local count, delay, saturated = 0, 0, 0
    for _, hive in ipairs(hives) do
        delay = math.max(delay, hive.lastDelay or 0)
        saturated = saturated + (hive.saturated or 0)
        local p = hive.position
        if count < 5 and (not player or player.force.is_chunk_charted(surface, {math.floor(p.x / 32), math.floor(p.y / 32)})) then
            line = line .. " [gps=" .. math.floor(p.x) .. "," .. math.floor(p.y) .. "," .. surface.name .. "]"
            count = count + 1
        end
    end
    emit(line)
    emit({"rampant-fronts.report-hives", delay, saturated})
end

commands.add_command('rampantAIReport', {"description.rampantFixed--aiReportCommand"}, rampantAIReport)

local function rampantForceMutations(event)
    local i = 0
    local basesTotal = 0

    for id, base in pairs(universe.bases) do
        basesTotal = basesTotal + 1
        if base and base.thisIsRampantEnemy then
            base.tier = 0
            i = i + 1
        end
    end
    game.print("Количество сил баз для изменения: ".. i.."/"..basesTotal)

end

commands.add_command('rampantForceMutations', "", rampantForceMutations)

local function rampantCreateCompressedBiter(event)
    local newEntity = game.players[event.player_index].surface.create_entity({
        name = "small-biter",
        position = {0, 0}
        })
    if newEntity then
        local compressedUnits = universe.compressedUnits
        compressedUnits[newEntity.unit_number] = {count = 10, entity = newEntity}
    end

end
--commands.add_command('rampantCreateCompressedBiter', "", rampantCreateCompressedBiter)

local function resetResourceSeetlerTick(event)
    local player = event.player_index and game.get_player(event.player_index)
    local surface = player and player.surface or (not event.player_index and game.surfaces.nauvis)
    local emit = player and game.print or localised_print
    local map = surface and universe.maps[surface.index]
    if map then
        map.resourceSettleTick = 0
        emit("Тик стабилизации ресурсов сброшен")
    else
        emit("Rampant: поверхность не управляется модом.")
    end
end
commands.add_command('resetResourceSeetlerTick', "", resetResourceSeetlerTick)

commands.add_command('rampantDebugMenu', "", player_command(GUI_Elements.rampantCreateDebugMenu))

if hasSpaceAgeMod then
    local function startDemolisherAttack(event)
        local surface = game.players[event.player_index].surface
        local map = universe.maps[surface.index]
        if not map then
            return
        end
        local demolishers = surface.find_entities_filtered({force = "enemy", type = "segmented-unit"})
        local demolishersCount = #demolishers

        local targetEntities
        local targetEntitiesCount
        if (demolishersCount > 0) then
            targetEntities = surface.find_entities_filtered({force = universe.activePlayerForces, type = {"accumulator", "assembling-machine", "furnace", "lab", "mining-drill", "rocket-silo", "solar-panel"}})
            targetEntitiesCount = #targetEntities
            if (targetEntitiesCount > 0) then
                local demolisherSource = demolishers[mRandom(1, demolishersCount)]
                local demolisher = surface.create_entity({
                    position= demolisherSource.position,
                    name = demolisherSource.name,
                    direction=demolisherSource.direction,
                    force = demolisherSource.force
                })
                if not map.wildDemolishers then
                    map.wildDemolishers = {}
                end
                map.wildDemolishers[demolisher.unit_number] = {entity = demolisher, hunger = 1}
                local targetEntity = targetEntities[mRandom(1, targetEntitiesCount)]
                universe.demolisherTriggers[demolisher.unit_number] = {
                    surface = surface,
                    demolisher = demolisher,
                    target = targetEntity,
                    detected = false
                    }
                -- game.print("startDemolisherAttack: [gps=" .. demolisher.position.x .. "," .. demolisher.position.y .. "," .. demolisher.surface.name .."]".. "unit_number="..demolisher.unit_number)	-- debug
            end
        end
    end

    commands.add_command('startDemolisherAttack', "", player_command(startDemolisherAttack))
end
