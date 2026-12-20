-- Suggestions for additional functionality are welcome
-- look in RampantFixedRemote\remote_interface_example.lua for some tips

-- now you can:
--	get/set maximum wave size: wave sizes are proportional to this value
--	get/set wave size: specifies the size of the waves directly and disables its recalculation
--  get array of LuaUnitGroup for rampant squads (only attack squads)
-- 	order to create an attack squad of a specified size or a default size.
--  get array of all enemy bases stats, or get enemy base stats for specified position / specified Id
-- 	directly set enemy base factions
-- 	get/set AI points and AI state for specified surface
--	get pheromones for specified chunk
--  set enemy base to grow

-- AI state is only available after initialization. Since Rampant Fixed 1.8.3, external control is
-- enabled on normal saves without a startup setting. _ExtCtrl calls still honor the saved control flag.

local aiPlanning = require("legacy/libs/AIPlanning")
local aiPredicates = require("legacy/libs/AIPredicates")
local peacefulMap = require("legacy/libs/PeacefulMap")
local baseUtils = require("legacy/libs/BaseUtils")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
local constants = require("legacy/libs/Constants")
local mapProcessor = require("legacy/libs/MapProcessor")
local aiAttackWave = require("legacy/libs/AIAttackWave")
local mapUtils = require("legacy/libs/MapUtils")
local aiBrain = require("legacy/libs/AIBrain")
local champions = require("legacy/libs/Champions")
local superHives = require("legacy/libs/SuperHives")
local config = require("legacy/config")

local function getBaseStats(base)
    if not base then
        return nil
    end
    local baseStats = {
    id = base.id,										-- number
    mapIndex = base.mapIndex,							-- its same as surface.index
    x = base.x,											-- 1st chunk, where base has been created. x, y coordinates
    y = base.y,
    thisIsRampantEnemy = base.thisIsRampantEnemy,		-- boolean. Only if true, base will mutate
    tierHandicap = base.tierHandicap,					-- 0..2. Lesser than base.tier. Actual tier = base.tier - base.tierHandicap.
    tier = base.tier,									-- number 1..10
    factions = {},										-- {factionName1 = number, ..., factionNameN = number }. Sum of numbers must be equal 1
    chunks = {}											-- list of base chunks coordinates (upper left corner) {{x = number, y = number}, ... ...,{x = number, y = number}}
    }
    local alignment
    if base.newAlignmentAndSteps then
        alignment = base.newAlignmentAndSteps[2]
    else
        alignment = base.alignment
    end

    for faction, rate in pairs(alignment) do
        baseStats.factions[faction] = rate
    end

    for chunk, _ in pairs(base.chunks) do
        if chunk and (type(chunk) == "table") then
            baseStats.chunks[#baseStats.chunks + 1] = {x = chunk.x, y = chunk.y}
        end
    end
    return baseStats
end

local function getFactionsList()
    local factions = {}
    for i=1,#constants.FACTION_SET do
        local faction = constants.FACTION_SET[i]
        factions[faction.type] = {tierMin = faction.acceptRate[1], tierMax = faction.acceptRate[2]}
    end
    return factions
end

local validAI_StateList = {}
validAI_StateList[constants.AI_STATE_PEACEFUL] = constants.stateEnglish[constants.AI_STATE_PEACEFUL]			-- [1]
validAI_StateList[constants.AI_STATE_AGGRESSIVE] = constants.stateEnglish[constants.AI_STATE_AGGRESSIVE]		-- [2]
validAI_StateList[constants.AI_STATE_RAIDING] = constants.stateEnglish[constants.AI_STATE_RAIDING]				-- [4]	-- its not typo. state 3 isn't exist
validAI_StateList[constants.AI_STATE_MIGRATING] = constants.stateEnglish[constants.AI_STATE_MIGRATING]			-- [5]
validAI_StateList[constants.AI_STATE_SIEGE] = constants.stateEnglish[constants.AI_STATE_SIEGE]					-- [6]
validAI_StateList[constants.AI_STATE_ONSLAUGHT] = constants.stateEnglish[constants.AI_STATE_ONSLAUGHT]			-- [7]
validAI_StateList[constants.AI_STATE_GROWING] = constants.stateEnglish[constants.AI_STATE_GROWING]				-- [8]


local function readyUniverse()
    local universe = storage.universe
    return universe and universe.maps and universe
end

local function externalControlUniverse()
    local universe = readyUniverse()
    if game and universe and universe.allowExternalControl then return universe end
end

local function managedMap(parameters)
    local universe = readyUniverse()
    if universe and type(parameters) == "table" then return universe.maps[parameters.surfaceIndex] end
end

local function waveMap(universe, surfaceIndex)
    if surfaceIndex ~= nil then return universe.maps[surfaceIndex] end
    local nauvis = game and game.surfaces.nauvis
    if nauvis and universe.maps[nauvis.index] then return universe.maps[nauvis.index] end
    local id, map = next(universe.maps)
    if id and not next(universe.maps, id) then return map end
end

local waveSizeValue = config.waveSizeValue

remote.add_interface("rampantFixed", {
    --------------------
    -- Return the saved control flag, or nil before Rampant initializes.
    allowExternalControl = function()
        local universe = readyUniverse()
        return universe and universe.allowExternalControl
    end
    ,
    --------------------
    -- set maximum wave size. Canceled if no value is passed, or a value outside the allowed range.
    -- parameters: {attackWaveMaxSize = number}
    -- return: number
    setWaveMaxSize_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or (parameters ~= nil and type(parameters) ~= "table") then return nil end
        universe.externalControlValues.attackWaveMaxSize = waveSizeValue(parameters and parameters.attackWaveMaxSize)
        aiPlanning.planningUniverse(universe, game.tick)
        return config.getAttackWaveMaxSize(universe)
    end
    ,
    --------------------
    -- return: number of maximum wave size
    -- note: Based on maximum wave size, the wave size is calculated
    getWaveMaxSize = function()
        local universe = readyUniverse()
        return universe and config.getAttackWaveMaxSize(universe)
    end
    ,
    --------------------
    -- set and freeze wave size. Canceled if no value is passed, or a value outside the allowed range
    -- parameters: {attackWaveSize = mean in [1,1000], surfaceIndex = optional number}
    -- With an index, override only that map. Resetting it restores the global default.
    -- return: number
    -- note: its average wave size, including all modifiers.  When forming attacking squads, this value is taken
    -- note: starting from 50% of the maximum size, the cost of the squad increases
    setWaveSize_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or (parameters ~= nil and type(parameters) ~= "table") then return nil end
        local surfaceIndex = parameters and parameters.surfaceIndex
        local map = waveMap(universe, surfaceIndex)
        if surfaceIndex ~= nil and not map then return nil end
        local value = waveSizeValue(parameters and parameters.attackWaveSize)
        if surfaceIndex ~= nil then
            map.externalWaveSize = value
        else
            universe.externalControlValues.attackWaveSize = value
        end
        aiPlanning.planningUniverse(universe, game.tick)
        return map and config.getAttackWaveSize(map)
    end
    ,
    --------------------
    -- return: number
    -- note: its average wave size, including all modifiers.  When forming attacking squads, this value is taken
    getWaveSize = function(parameters)
        local universe = readyUniverse()
        if not universe or (parameters ~= nil and type(parameters) ~= "table") then return nil end
        local map = waveMap(universe, parameters and parameters.surfaceIndex)
        return map and config.getAttackWaveSize(map)
    end
    ,
    --------------------
    -- return: array of luaUnitGroup. All surfaces. Only Rampant squads. Settlers and underground attacks are not in this list
    getRampantAttackGroups = function()
        local universe = readyUniverse()
        if not universe then return nil end
        local groups = {}
        for _, squad in pairs(universe.groupNumberToSquad) do
            if squad.map and not squad.settlers and not squad.undergoundAttack and squad.group and squad.group.valid then
                groups[#groups+1] = squad.group
            end
        end
        return groups
    end
    ,
    --------------------
    -- Creates an attack squad based on the current AI mode. Won't spawn a squad if peaceful mode, no suitable nests, or no biters near nests or no player base
    -- It is not recommended to call many times per tick: the procedure for gathering a squad is resource-intensive.
    -- A newly created squad must first gather at a rally point before it is ready to attack.
    -- If the AI does not have enough action points, then squad will be free
    --
    -- parameters: {surfaceIndex = number, ignoreSquadLimit = bool, size = nil or numeric}
    -- 		ignoreSquadLimit - allow to create more squads then "rampantFixed--maxNumberOfSquads"
    -- 		size (optional)- number of squad members. If not specified, the default squad size is used. If there are no so many biters, then the actual size will be smaller
    --
    -- return: LuaUnitGroup or nil, if cant create squad
    createSquad_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or type(parameters) ~= "table" then return nil end
        local map = universe.maps[parameters.surfaceIndex]
        if not map then return nil end
        local remoteInterfaceParameters = {ignoreSquadLimit = parameters.ignoreSquadLimit}
        if parameters.size ~= nil then
            local size = waveSizeValue(parameters.size)
            if not size or size ~= math.floor(size) then return nil end
            remoteInterfaceParameters.size = size
        end

        for i = 1, 10 do
            remoteInterfaceParameters.i = i
            mapProcessor.processSpawners(map, game.tick, remoteInterfaceParameters)
            if remoteInterfaceParameters.squad then
                return remoteInterfaceParameters.squad.group
            end
        end
        return nil
    end
    ,
    --------------------
    -- parameters: {surfaceIndex = number, position = {x = number , y = number}}
    --
    -- return: table of base stats or nil, if no base
    -- see the list of props in the "local function getBaseStats "
    getBaseByPosition = function(parameters)
        local map = managedMap(parameters)
        if not (map and parameters.position) then return nil end

        local chunk = mapUtils.getChunkByPosition(map, parameters.position)
        if (chunk == -1) then
            return nil
        end
        local base = chunkPropertyUtils.getChunkBase(map, chunk)
        if not base then
            return nil
        end
        return getBaseStats(base)
    end
    ,
    --------------------
    -- parameters: {id = number}
    -- return: table of base stats or nil, if no base
    getBaseById = function(parameters)
        local universe = readyUniverse()
        if universe and type(parameters) == "table" then
            return getBaseStats(universe.bases[parameters.id])
        end
    end
    ,
    --------------------
    -- return array of bases stats (look at getBaseStats)
    getBases = function()
        local universe = readyUniverse()
        if not universe then return nil end
        local bases = {}
        for _, base in pairs(universe.bases) do
            bases[#bases+1] = getBaseStats(base)
        end
        return bases
    end
    ,
    --------------------
    -- Returns a factions based on the mod settings (players can disable factions in the launch options)
    -- return: table {
    -- 		factionName1 = {tierMin = Number, tierMax = Number},
    --		...,
    --		factionNameN = ...}
    getFactions = function()
        return getFactionsList()
    end
    ,
    --------------------
    -- Returns a factions for specified tier.
    -- parameters: {tier = Number 1..10}
    -- return: table {
    -- 		factionName1 = {tierMin = Number, tierMax = Number},
    --		...,
    --		factionNameN = ...}
    getFactionsByTier = function(parameters)
        local factions = {}
        if parameters and parameters.tier and (type(parameters.tier) == "number") then
            for i=1,#constants.FACTION_SET do
                local faction = constants.FACTION_SET[i]
                if (faction.acceptRate[1]<=parameters.tier) and faction.acceptRate[2]>=parameters.tier then
                    factions[faction.type] = {tierMin = faction.acceptRate[1], tierMax = faction.acceptRate[2]}
                end
            end
        end
        return factions
    end

    ,
    --------------------
    -- Assigns a set of factions to the base. The mutation will happen by itself, after some time
    --
    -- parameters: {id = number, factions = {factionName1 = rate1, factionName2 = rate2}}
    -- sum of rates must be = 1
    -- The number of factions should preferably be equal 2, although 1 or 3+ will also work.
    -- return:
    --	-1 if no parameters or wrong parameters (wrong base id, missed "factions", etc...)
    --  -2 if sum of rates not equals 1
    -- 	1 if set is successful
    --
    -- note: missed factions will be write as "neutral" faction
    -- note: it can take up to 10 minutes between the installation of new genes and the actual mutation. Depends
    -- 		  	on the size of the map and how long ago there was a mutation in the chunk. Mutation is not possible more than once every 10 minutes
    --			also, if there is already a mass mutation in the chunk at the time the command is issued, then the delay will increase
    setBaseFactions_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe then return nil end
        if type(parameters) ~= "table" or type(parameters.id) ~= "number" then
            return -1
        end
        local base = universe.bases[parameters.id]
        if not base then
            return -1
        end
        if type(parameters.factions) ~= "table" then
            return -1
        end
        -- lets check new factions for mistakes
        local factionsList = getFactionsList()
        local sumRates = 0
        local baseFactions = {}
        for faction, rate in pairs(parameters.factions) do
            if type(faction) == "string" and type(rate) == "number" and rate >= 0 and rate <= 1.01 then
                sumRates = sumRates + rate
                if factionsList[faction] then
                    baseFactions[faction] = (baseFactions[faction] or 0) + rate
                else
                    baseFactions["neutral"] = (baseFactions["neutral"] or 0) + rate
                end
            else
                return -1
            end
        end

        if (sumRates >= 0.99) and (sumRates <= 1.01) then
            local tick = game.tick
            base.newAlignmentAndSteps = nil
            base.alignment = baseFactions
            base.changingEntities = true
            base.nextMutationTick = tick + 54000	-- prevent ingame mutations for 15 min
            for chunk, _ in pairs(base.chunks) do
                chunk.nextMutationTick = tick
            end
            return 1
        else
            return -2
        end
    end
    ,
    --------------------
    -- parameters: {surfaceIndex = number}
    -- return: nil or number of points
    getAI_points = function(parameters)
        local map = managedMap(parameters)
        return map and map.points
    end

    ,
    --------------------
    -- Set AI points for the managed surface if external control is available and points are provided.
    -- parameters: {surfaceIndex = number,  points = number}
    -- return: nil or number of points
    -- note: attack squad cost 175 points (can vary from 90 to 350, depending on various modifiers). But it is worth focusing on the value 175
    setAI_points_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or type(parameters) ~= "table" or type(parameters.surfaceIndex) ~= "number" then
            return nil
        end
        local map = universe.maps[parameters.surfaceIndex]
        if not map then return nil end
        local points = parameters.points
        if points ~= nil then
            if type(points) ~= "number" or points ~= points then return nil end
            map.points = math.max(0, math.min(100000, points))
        end
        return map.points
    end
    ,
    --------------------
    -- Set AI state for the managed surface if external control is available.
    -- parameters: {surfaceIndex = number,  state = number}
    -- return: nil or the new state and its English name
    setAI_state_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or type(parameters) ~= "table" or type(parameters.surfaceIndex) ~= "number" then
            return nil
        end
        local map = universe.maps[parameters.surfaceIndex]
        if not map then
            return nil
        end
        if (not parameters.state) or (not validAI_StateList[parameters.state]) then
            return nil
        end

        map.state = parameters.state
        return {state = map.state, stateEnglish = validAI_StateList[map.state]}
    end
    ,
    --------------------
    -- parameters: {surfaceIndex = number}
    -- return: nil or number
    getAI_state = function(parameters)
        local map = managedMap(parameters)
        if not map then return nil end
        return {state = map.state, stateEnglish = validAI_StateList[map.state]}
    end
    ,
    --------------------
    -- return: table {
    -- 	1 = "AI_STATE_PEACEFUL",
    -- 	2 =
    --	..
    -- 	}
    getValidAI_StateList = function()
        return validAI_StateList
    end

    ,
    --------------------
    -- Paranoidal: read-only truce data for EvoUI and Big Monsters.
    -- parameters: {surfaceIndex = number, includeEvolution = boolean?}
    -- return: nil (AI off or the map is peaceful) or {minEvo = number (percent), peaceful = boolean (AI state),
    --         truce = boolean (evolution or peace period not reached), evolution = number (0..1, if requested)}
    getTruceInfo = function(parameters)
        local map = managedMap(parameters)
        -- No truce to count down on a peaceful map (no enemy bases).
        if not (map and map.surface and map.surface.valid and game) or peacefulMap.active() then
            return nil
        end
        local evolution
        if parameters.includeEvolution == true then
            evolution = game.forces.enemy.get_evolution_factor(map.surface)
        end
        local truce, minEvo = aiPredicates.truceInfo(map, game.tick, evolution)
        if not minEvo then return nil end
        return {minEvo = minEvo, peaceful = (map.state == constants.AI_STATE_PEACEFUL), truce = truce, evolution = evolution}
    end

    ,
    --------------------
    -- Paranoidal: an attack on a target ordered by another mod (Big Monsters swarms and rocket silo attacks through
    -- mferrari_lib CallFrenzyAttack). Rampant squads of the nests in reach, nearest first, strike the target until the
    -- number of units is sent (at most the attack wave size each, at most 20 squads, none below 5 units); free for the
    -- AI. Not sent in the peaceful AI state, on a peaceful surface or by day in the nocturnal mode.
    -- parameters: {surfaceIndex = number, position = {x, y}, units = number, searchRadius = number (tiles, 1500)}
    -- return: nil - Rampant does not manage attacks there (AI off on the surface, external control off): the caller
    --         attacks by itself; a number - units sent (0: no attack now or no nest in reach)
    strikePosition_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe then return nil end
        if not (type(parameters) == "table" and type(parameters.surfaceIndex) == "number" and type(parameters.position) == "table") then
            return nil
        end
        local map = universe.maps[parameters.surfaceIndex]
        if not (map and map.surface and map.surface.valid) then
            return nil
        end
        if not aiPredicates.attackAllowed(map, game.tick) then
            return 0
        end
        local position = parameters.position
        local x, y = position.x or position[1], position.y or position[2]
        local function finite(v) return type(v) == "number" and math.abs(v) <= 2^30 end
        if not finite(x) or not finite(y) then return 0 end
        local units = tonumber(parameters.units)
        if not units or not (units >= 1 and units < math.huge) then return 0 end
        local radius = tonumber(parameters.searchRadius)
        if not radius or not (math.abs(radius) < math.huge) then radius = 1500 end
        local searchRadius = math.min(math.max(radius, 64), 3000)
        return aiAttackWave.formStrikeSquads(map, {x = x, y = y}, math.floor(math.min(units, 1000)), searchRadius, game.tick)
    end

    ,
    --------------------
    -- Paranoidal: read-only snapshot of what the AI has learned on a surface.
    -- parameters: {surfaceIndex = number}
    -- return: nil (no Rampant AI or no data yet) or {tactics = {[name] = {value, samples}}, states = {[AI state] = {value, samples}},
    --         flights = {[kind] = {value, samples}}, outcomes, failStreak, winStreak, rethinking, pressing,
    --         weakTargets, strongTargets, dominantDamage}
    getAILearning = function(parameters)
        local map = managedMap(parameters)
        if not map then
            return nil
        end
        return aiBrain.learningData(map)
    end

    ,
    --------------------
    -- Paranoidal: spawns a champion or an hour boss now (no timer, no limit), as the timer would: from a nest within
    -- reach of the base towards its most defended spot.
    -- parameters: {surfaceIndex = number, kind = "champion" | "hourBoss", unitType = nil | "biter" | "spitter" | "flyer"}
    -- return: the LuaEntity or nil
    spawnChampion_ExtCtrl = function(parameters)
        local universe = externalControlUniverse()
        if not universe or type(parameters) ~= "table" or not parameters.surfaceIndex then
            return nil
        end
        return champions.spawnNow(universe, parameters.surfaceIndex, parameters.kind or "champion", parameters.unitType)
    end

    ,
    --------------------
    -- Paranoidal: read-only list of living champions and hour bosses
    -- return: {units = {{unitNumber, kind, name, state, pool, poolMax, nameIndex, color, health, maxHealth, speed,
    --         position, home, target}}, corpses = number, nextTick = {[kind] = tick}}
    getChampions = function()
        local universe = readyUniverse()
        if not universe then
            return nil
        end
        return champions.report(universe)
    end

    ,
    --------------------
    -- Paranoidal: read-only list of living super-hives (libs/SuperHives.lua)
    -- parameters: nil or {surfaceIndex = number}
    -- return: {{unitNumber, name, surfaceIndex, position, health, maxHealth}}
    getSuperHives = function(parameters)
        local universe = readyUniverse()
        if not universe then
            return nil
        end
        return superHives.report(universe, parameters and parameters.surfaceIndex)
    end

    ,
    --------------------
    -- Returns a pheromones in specificed chunk
    -- parameters: {surfaceIndex = number, position = {x = number , y = number}}
    -- return: table {BASE_PHEROMONE = number, BASE_DETECTION_PHEROMONE = number, PLAYER_PHEROMONE = number, RESOURCE_PHEROMONE = number} (or nil if surface ignored or	chunk isn't generated or not processed yet)
    getPheromones = function(parameters)
        local map = managedMap(parameters)
        if not (map and parameters.position) then return nil end
        local chunk = mapUtils.getChunkByPosition(map, parameters.position)
        if (chunk == -1) then
            return nil
        end
        local pheromones = {}
        pheromones["BASE_PHEROMONE"] = chunk[constants.BASE_PHEROMONE] or 0							-- most attacks go the way of increasing this pheromone. Reduced by 10% per chunk. Hugely reduced when passing through a chunk with a lot of defense. A large number of losses also reduces this value
        pheromones["BASE_DETECTION_PHEROMONE"] = chunk[constants.BASE_DETECTION_PHEROMONE] or 0		-- max value 10000. Reduced by 10% per chunk. Military biuldings set BASE_DETECTION_PHEROMONE to 10000. Other buildings are different. If there are few buildings, then there will be less than 10000
        pheromones["PLAYER_PHEROMONE"] = chunk[constants.PLAYER_PHEROMONE] or 0						-- max value 300, if player(s) inside this chunk (and no defence). Reduced by 55% per chunk
        pheromones["RESOURCE_PHEROMONE"] = chunk[constants.RESOURCE_PHEROMONE] or 0					-- normalized resource estimate. Find out empirically.
        -- note: pheromones are weakened more if the chunk is poorly passable.
        --			pheromones are not transmitted from an adjacent chunk if the rampant thinks there is no passage
        --			pheromones also spread diagonally
        --			Keep in mind that pheromones do not spread immediately, and the situation on the map changes
        return pheromones
    end
    -- ,
    -- setBaseToGrow_ExtCtrl = function(parameters)
        -- local universe = storage.universe
        -- if not universe.allowExternalControl then
            -- return nil
        -- end
        -- if (not parameters) or (not parameters.id) then
            -- return -1
        -- end
        -- local base = universe.bases[parameters.id]
        -- if not base then
            -- return -1
        -- end

        -- universe.growingBases[base.id] = {tick = 0, nests = 5, worms = 5}
        -- return 1
    -- end
    }
)
