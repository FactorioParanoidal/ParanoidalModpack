if chunkPropertyUtilsG then
    return chunkPropertyUtilsG
end
local chunkPropertyUtils = {}

local constants = require("Constants")
local chunkQueue = require("ChunkQueue")

-- constants

local PLAYER_PHEROMONE = constants.PLAYER_PHEROMONE
local BASE_PHEROMONE = constants.BASE_PHEROMONE
local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE		-- + !КДА

local MOVEMENT_GENERATOR_PERSISTANCE = constants.MOVEMENT_GENERATOR_PERSISTANCE
local CHUNK_ALL_DIRECTIONS = constants.CHUNK_ALL_DIRECTIONS

-- imported functions

local mMin = math.min
local mRandom = math.random

-- module code
function chunkPropertyUtils.thisIsNewEnemyPosition(universe, x, y)
	if not universe.ALLOW_OTHER_ENEMIES then
		return true
	end
	if not universe.NEW_ENEMIES_SIDE then
		return true
	end
	
		
	local NEW_ENEMIES_SIDE = universe.NEW_ENEMIES_SIDE	
	if NEW_ENEMIES_SIDE	== "MIXED" then
		local retVal = (mRandom() <= 0.6)
		return retVal
	elseif NEW_ENEMIES_SIDE	== "NORTH" then
		return (y<0)
	elseif NEW_ENEMIES_SIDE	== "EAST" then	
		return (x>=0)
	elseif NEW_ENEMIES_SIDE	== "SOUTH" then	
		return (y>=0)
	elseif NEW_ENEMIES_SIDE	== "WEST" then	
		return (x<0)
	elseif NEW_ENEMIES_SIDE	== "NORTH-EAST" then	
		return ((y<0) and (x>=0))
	elseif NEW_ENEMIES_SIDE	== "SOUTH-EAST" then	
		return ((y>=0) and (x>=0))
	elseif NEW_ENEMIES_SIDE	== "SOUTH-WEST" then	
		return ((y>=0) and (x<0))
	elseif NEW_ENEMIES_SIDE	== "NORTH-WEST" then	
		return ((y<0) and (x<0))
	end	
	return false	
end

function chunkPropertyUtils.getPlayerTurretCount(map, chunk)
    return map.chunkToPlayerTurrets[chunk] or 0
end

function chunkPropertyUtils.getNestCount(map, chunk)
    return map.chunkToNests[chunk] or 0
end

function chunkPropertyUtils.getTurretCount(map, chunk)
    return map.chunkToTurrets[chunk] or 0
end

function chunkPropertyUtils.getTrapCount(map, chunk)
    return map.chunkToTraps[chunk] or 0
end

function chunkPropertyUtils.getUtilityCount(map, chunk)
    return map.chunkToUtilities[chunk] or 0
end

function chunkPropertyUtils.getHiveCount(map, chunk)
    return map.chunkToHives[chunk] or 0
end


function chunkPropertyUtils.setPlayerTurretCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToPlayerTurrets[chunk] = nil
    else
        map.chunkToPlayerTurrets[chunk] = count
    end
end

function chunkPropertyUtils.setTurretCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToTurrets[chunk] = nil
    else
        map.chunkToTurrets[chunk] = count
    end
end

function chunkPropertyUtils.setHiveCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToHives[chunk] = nil
    else
        map.chunkToHives[chunk] = count
    end
end

function chunkPropertyUtils.setTrapCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToTraps[chunk] = nil
    else
        map.chunkToTraps[chunk] = count
    end
end

function chunkPropertyUtils.setUtilityCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToUtilities[chunk] = nil
    else
        map.chunkToUtilities[chunk] = count
    end
end

function chunkPropertyUtils.setNestCount(map, chunk, count)
    if (count <= 0) then
        map.chunkToNests[chunk] = nil
        if (map.processMigrationIterator == chunk) then
            map.processMigrationIterator = nil
        end
        if (map.processNestIterator == chunk) then
            map.processNestIterator = nil
        end
    else
        map.chunkToNests[chunk] = count
    end
end

-- Only scanGenerated lends the exact, still unpublished object to initialScan.
-- An empty slot alone is never permission to reattach a retired chunk.
function chunkPropertyUtils.canAssign(map, chunk, preparing)
    if not chunk or chunk == -1 or not map.surface.valid or map.universe.maps[map.surface.index] ~= map then
        return false
    end
    local column = map[chunk.x]
    local live = column and column[chunk.y]
    if preparing then return preparing == chunk and not live end
    return live == chunk
end

local function currentBase(map, base)
    return base and base.mapGeneration == map.baseGeneration and base.mapIndex == map.surface.index
        and map.universe.bases[base.id] == base
end

function chunkPropertyUtils.getChunkBase(map, chunk)
    local base = map.chunkToBase[chunk]
    if currentBase(map, base) then return base end
end

-- A legacy base must finish its ordinary centre scans before its totals
-- can drive a mutation. A scanned chunk with no spawners is complete too.
function chunkPropertyUtils.finishCentreScan(base, chunk)
    local pending = base.pendingCentres
    if pending and pending[chunk] then
        pending[chunk] = nil
        if not next(pending) then base.pendingCentres = nil end
    end
end

function chunkPropertyUtils.removeChunkBase(map, chunk, base)
    local owner = map.chunkToBase[chunk]
    base = base or owner
    if not base then return end
    base.chunks[chunk] = nil
    chunkPropertyUtils.finishCentreScan(base, chunk)
    if base.chunkFactions then base.chunkFactions[chunk] = nil end
    base.factionsTotal = nil
    if owner == base then
        map.chunkToBase[chunk] = nil
        -- A queued mutation cannot survive an A -> B -> A round trip.
        chunk.ownerEpoch = (chunk.ownerEpoch or 0) + 1
        chunk.nextMutationTick = nil
    end
end

local function oweCentre(base, chunk)
    base.pendingCentres = base.pendingCentres or {}
    base.pendingCentres[chunk] = true
    base.factionsTotal = nil
end

-- Only createBase can supply a not-yet-published base. Repair, growth and
-- events must use a registered owner and a published chunk.
function chunkPropertyUtils.setChunkBase(map, chunk, base, preparing, creating)
    if not chunkPropertyUtils.canAssign(map, chunk, preparing) then return end
    if creating then
        if creating ~= base or base.id ~= map.universe.baseId or map.universe.bases[base.id]
                or base.mapIndex ~= map.surface.index or base.mapGeneration ~= map.baseGeneration then return end
    elseif not currentBase(map, base) then return end
    local previous = map.chunkToBase[chunk]
    if previous == base then
        if base.chunks[chunk] then return base end
        -- Restoring a missing reverse link is not a census of an empty centre.
        if base.thisIsRampantEnemy and not chunkPropertyUtils.primaryCounts(base)[chunk] then
            oweCentre(base, chunk)
        end
    elseif previous then
        local unknown = not currentBase(map, previous) or not previous.chunks[chunk]
            or not previous.countsByCentre or not previous.thisIsRampantEnemy
            or (previous.pendingCentres and previous.pendingCentres[chunk])
        local counts = not unknown and previous.chunkFactions[chunk]
        chunkPropertyUtils.removeChunkBase(map, chunk, previous)
        if base.thisIsRampantEnemy then
            local primary = chunkPropertyUtils.primaryCounts(base)
            primary[chunk] = counts or nil
            base.factionsTotal = nil
            if unknown then oweCentre(base, chunk) else chunkPropertyUtils.finishCentreScan(base, chunk) end
        end
    end
    map.chunkToBase[chunk] = base
    base.chunks[chunk] = true
    return base
end

-- Only centres count for faction statistics. Old intersection counts are derived
-- data; retire them per base on first use, not in a map-wide migration.
function chunkPropertyUtils.primaryCounts(base)
    if not base.countsByCentre then
        base.chunkFactions, base.factionsTotal = {}, nil
        if base.thisIsRampantEnemy and next(base.chunks) then
            local pending = {}
            for chunk in pairs(base.chunks) do pending[chunk] = true end
            base.pendingCentres = pending
        end
        base.countsByCentre = true
    end
    return base.chunkFactions
end

function chunkPropertyUtils.adjustFaction(base, chunk, faction, amount)
    if not (base and faction and base.thisIsRampantEnemy and base.chunks[chunk]) then return end
    local primary = chunkPropertyUtils.primaryCounts(base)
    if base.pendingCentres and base.pendingCentres[chunk] then return end
    local counts = primary[chunk]
    if not counts then
        if amount < 0 then return end
        counts = {}
        primary[chunk] = counts
    end
    local count = (counts[faction] or 0) + amount
    counts[faction] = count > 0 and count or nil
    if not next(counts) then primary[chunk] = nil end
    base.factionsTotal = nil
end


function chunkPropertyUtils.getEnemyStructureCount(map, chunk)
    return (map.chunkToNests[chunk] or 0) + (map.chunkToTurrets[chunk] or 0) + (map.chunkToTraps[chunk] or 0) +
        (map.chunkToUtilities[chunk] or 0) + (map.chunkToHives[chunk] or 0)
end
function chunkPropertyUtils.getEnemySpawnersCount(map, chunk)
    return (map.chunkToNests[chunk] or 0) + (map.chunkToHives[chunk] or 0)
end

function chunkPropertyUtils.getRetreatTick(map, chunk)
    return map.chunkToRetreats[chunk] or 0
end

function chunkPropertyUtils.getRallyTick(map, chunk)
    return map.chunkToRallys[chunk] or 0
end

function chunkPropertyUtils.setRallyTick(map, chunk, tick)
    map.chunkToRallys[chunk] = tick
end

function chunkPropertyUtils.setRetreatTick(map, chunk, tick)
    map.chunkToRetreats[chunk] = tick
end

function chunkPropertyUtils.setResourceGenerator(map, chunk, resourceGenerator)
    if (resourceGenerator <= 0) then
        map.chunkToResource[chunk] = nil
    else
        map.chunkToResource[chunk] = resourceGenerator
    end
end

function chunkPropertyUtils.getResourceGenerator(map, chunk)
    return map.chunkToResource[chunk] or 0
end

function chunkPropertyUtils.addResourceGenerator(map, chunk, delta)
    map.chunkToResource[chunk] = (map.chunkToResource[chunk] or 0) + delta
end

function chunkPropertyUtils.getDeathGenerator(map, chunk)
    return map.chunkToDeathGenerator[chunk] or 0
end

function chunkPropertyUtils.getPassable(map, chunk)
    return map.chunkToPassable[chunk] or CHUNK_ALL_DIRECTIONS
end


function chunkPropertyUtils.getRaidNestActiveness(map, chunk)
    return map.chunkToActiveRaidNest[chunk] or 0
end

function chunkPropertyUtils.setRaidNestActiveness(map, chunk, value)
    if (value <= 0) then
        if (map.chunkToActiveRaidNest[chunk] ~= nil) then
            map.activeRaidNests = map.activeRaidNests - 1
        end
        if (map.processActiveRaidSpawnerIterator == chunk) then
            map.processActiveRaidSpawnerIterator = nil
        end
        map.chunkToActiveRaidNest[chunk] = nil
    else
        if (map.chunkToActiveRaidNest[chunk] == nil) then
            map.activeRaidNests = map.activeRaidNests + 1
        end
        map.chunkToActiveRaidNest[chunk] = value
    end
end

function chunkPropertyUtils.getNestActiveTick(map, chunk)
    return map.tickActiveNest[chunk] or 0
end

function chunkPropertyUtils.setNestActiveTick(map, chunk, tick)
    if (tick == 0) then
        map.tickActiveNest[chunk] = nil
    else
        map.tickActiveNest[chunk] = tick
    end
end

function chunkPropertyUtils.getNestActiveness(map, chunk)
    return map.chunkToActiveNest[chunk] or 0
end

function chunkPropertyUtils.setNestActiveness(map, chunk, value)
    if (value <= 0) then
        if (map.chunkToActiveNest[chunk] ~= nil) then
            map.activeNests = map.activeNests - 1
        end
        if (map.processActiveSpawnerIterator == chunk) then
            map.processActiveSpawnerIterator = nil
        end
        map.chunkToActiveNest[chunk] = nil
    else
        if (map.chunkToActiveNest[chunk] == nil) then
            map.activeNests = map.activeNests + 1
        end
        map.chunkToActiveNest[chunk] = value
    end
end

function chunkPropertyUtils.setPassable(map, chunk, value)
    if (value == CHUNK_ALL_DIRECTIONS) then
        map.chunkToPassable[chunk] = nil
    else
        map.chunkToPassable[chunk] = value
    end
end

function chunkPropertyUtils.getPathRating(map, chunk)
    return map.chunkToPathRating[chunk] or 1
end

function chunkPropertyUtils.setPathRating(map, chunk, value)
    if (value == 1) then
        map.chunkToPathRating[chunk] = nil
    else
        map.chunkToPathRating[chunk] = value
    end
end

function chunkPropertyUtils.addDeathGenerator(map, chunk, value)
    -- A saved route or a disbanding group can outlive its last known square.
    if not chunkQueue.isLive(map, chunk) then return end
    map.chunkToDeathGenerator[chunk] = (map.chunkToDeathGenerator[chunk] or 0) + value
end

function chunkPropertyUtils.addVictoryGenerator(map, chunk, value)
    map.chunkToVictory[chunk] = (map.chunkToVictory[chunk] or 0) + value
end

function chunkPropertyUtils.decayDeathGenerator(map, chunk)
    local gen = map.chunkToDeathGenerator[chunk]
    if gen then
        gen = gen * MOVEMENT_GENERATOR_PERSISTANCE

        if (gen >= -2) and (gen <= 2) then
            map.chunkToDeathGenerator[chunk] = nil
        else
            map.chunkToDeathGenerator[chunk] = gen
        end
    end
end

function chunkPropertyUtils.getPlayerBaseGenerator(map, chunk, pheromoneType)
	if (not pheromoneType) or (pheromoneType == BASE_PHEROMONE) then
		return map.chunkToPlayerBase[chunk] or 0
	elseif pheromoneType == BASE_DETECTION_PHEROMONE then
		return map.chunkToPlayerBaseDetection[chunk] or 0	
	else
		return 0
	end
end

function chunkPropertyUtils.addSquadToChunk(map, chunk, squad)
    local chunkToSquad = map.chunkToSquad

    if squad.chunk ~= chunk and chunkQueue.isLive(map, chunk) then
        chunkPropertyUtils.removeSquadFromChunk(map, squad)
        local squads = chunkToSquad[chunk]
        if not squads then
            squads = {}
            chunkToSquad[chunk] = squads
        end
        squads[squad.groupNumber] = squad
        squad.chunk = chunk
    end
end

function chunkPropertyUtils.removeSquadsFromChunk(map, chunk)
    local chunkToSquad = map.chunkToSquad
    local squads = chunkToSquad[chunk]
	if squads then
        for _, squad in pairs(squads) do
            if squad.chunk == chunk then squad.chunk = nil end
        end
		chunkToSquad[chunk] = nil
	end	
end

function chunkPropertyUtils.removeSquadFromChunk(map, squad)
    local chunkToSquad = map.chunkToSquad
    local chunk = squad.chunk
    squad.chunk = nil
    local squads = chunkToSquad[chunk]
    if squads and squads[squad.groupNumber] == squad then
        squads[squad.groupNumber] = nil
        if next(squads) == nil then
            chunkToSquad[chunk] = nil
        end
    end
end

-- Older saves can have traces under -1 or a removed object, outside every
-- live queue. Walk those two indices once, on the map's own resource turn.
-- A saved cursor is a candidate, never permission to call next on a dead key.
function chunkPropertyUtils.repairTraces(map)
    local sweep = map.traceSweep or {}
    map.traceSweep = sweep
    local index = sweep.squads and map.chunkToSquad or map.chunkToDeathGenerator
    for _ = 1, 16 do
        local c = sweep.key
        if not c or not index[c] then c = next(index) end
        local following
        if c then
            following = next(index, c)
            if not chunkQueue.isLive(map, c) then
                if sweep.squads then
                    -- Charge even a large bucket one member at a time. Never
                    -- cancel the mission or erase an already updated binding.
                    local bucket = index[c]
                    local id, squad = next(bucket)
                    if id then
                        if squad.chunk == c then squad.chunk = nil end
                        bucket[id] = nil
                    end
                    if next(bucket) then following = c else index[c] = nil end
                else
                    index[c] = nil
                end
            end
        end
        sweep.key = following
        if not following then
            if sweep.squads then map.traceSweep = true; return end
            sweep.squads = true
            index = map.chunkToSquad
        end
    end
end

function chunkPropertyUtils.getSquadsOnChunk(map, chunk)
    return map.chunkToSquad[chunk] or map.emptySquadsOnChunk
end

function chunkPropertyUtils.setPlayerBaseGenerator(map, chunk, playerGenerator, pheromoneType)
	local chunkToPlayerBaseGenerator
	if pheromoneType == BASE_PHEROMONE then
		chunkToPlayerBaseGenerator = map.chunkToPlayerBase
	elseif pheromoneType == BASE_DETECTION_PHEROMONE then
		chunkToPlayerBaseGenerator = map.chunkToPlayerBaseDetection
	else
		return
	end
			
    if (playerGenerator < 1) then
        chunkToPlayerBaseGenerator[chunk] = nil
    else
        chunkToPlayerBaseGenerator[chunk] = playerGenerator
   end
end

function chunkPropertyUtils.addPlayerBaseGenerator(map, chunk, playerGenerator, pheromoneType)
	if pheromoneType == BASE_PHEROMONE then
		map.chunkToPlayerBase[chunk] = (map.chunkToPlayerBase[chunk] or 0) + playerGenerator
	elseif pheromoneType == BASE_DETECTION_PHEROMONE then
		map.chunkToPlayerBaseDetection[chunk] = (map.chunkToPlayerBaseDetection[chunk] or 0) + playerGenerator		
	end
end

function chunkPropertyUtils.processNestActiveness(map, chunk)
    local nests = chunkPropertyUtils.getNestCount(map, chunk)
    if (nests > 0) then
        local surface = map.surface
        local activeness = chunkPropertyUtils.getNestActiveness(map, chunk)
        local universe = map.universe
        local raidActiveness = chunkPropertyUtils.getRaidNestActiveness(map, chunk)
		if (chunk[BASE_DETECTION_PHEROMONE] > map.raiding_minimum_base_threshold) then
			chunkPropertyUtils.setRaidNestActiveness(map, chunk, mMin(raidActiveness + 3, 20))
		else
			chunkPropertyUtils.setRaidNestActiveness(map, chunk, raidActiveness - 1)
		end
        if universe.attackUsePlayer and (chunk[PLAYER_PHEROMONE] > universe.attackPlayerThreshold) then
            chunkPropertyUtils.setNestActiveness(map, chunk, mMin(activeness + 5, 20))
		elseif (chunk[BASE_DETECTION_PHEROMONE] > map.no_pollution_attack_threshold) then 
            chunkPropertyUtils.setNestActiveness(map, chunk, mMin(activeness + 5, 20))	
       elseif (chunk[BASE_DETECTION_PHEROMONE] > 0) then
			-- Restored from Beta 8 (RampantFixed 1.8.3): pollution reaching the nest or a neighbouring
			-- chunk wakes it as an ordinary active nest while the base is detected at all.
			local pollutionThreshold = 3
			if (surface.get_pollution({chunk.x, chunk.y}) > pollutionThreshold)
				or (surface.get_pollution({chunk.x+32, chunk.y}) > pollutionThreshold)
				or (surface.get_pollution({chunk.x-32, chunk.y}) > pollutionThreshold)
				or (surface.get_pollution({chunk.x, chunk.y+32}) > pollutionThreshold)
				or (surface.get_pollution({chunk.x, chunk.y-32}) > pollutionThreshold)
			then
				chunkPropertyUtils.setNestActiveness(map, chunk, mMin(activeness + 5, 20))
			else
				chunkPropertyUtils.setNestActiveness(map, chunk, activeness - 2)
			end
        else
            chunkPropertyUtils.setNestActiveness(map, chunk, activeness - 5)
            chunkPropertyUtils.setRaidNestActiveness(map, chunk, raidActiveness - 5)
        end
    else
        chunkPropertyUtils.setNestActiveness(map, chunk, 0)
        chunkPropertyUtils.setRaidNestActiveness(map, chunk, 0)
    end
end


chunkPropertyUtilsG = chunkPropertyUtils
return chunkPropertyUtils
