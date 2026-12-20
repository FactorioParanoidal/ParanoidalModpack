if aiPlanningG then
    return aiPlanningG
end
local aiPlanning = {}

-- imports

local constants = require("legacy/libs/Constants")
local chatNames = require("legacy/libs/ChatNames")
local mathUtils = require("legacy/libs/MathUtils")
local config = require("legacy/config")
local aiBrain = require("legacy/libs/AIBrain")
local peacefulMap = require("legacy/libs/PeacefulMap")

local aiPredicates = require("legacy/libs/AIPredicates")

-- constants

local NO_RETREAT_BASE_PERCENT = constants.NO_RETREAT_BASE_PERCENT
local NO_RETREAT_EVOLUTION_BONUS_MAX = constants.NO_RETREAT_EVOLUTION_BONUS_MAX
local RAIDING_MINIMUM_BASE_THRESHOLD = constants.RAIDING_MINIMUM_BASE_THRESHOLD
local NO_POLLUTION_ATTACK_THRESHOLD = constants.NO_POLLUTION_ATTACK_THRESHOLD

local AI_STATE_PEACEFUL = constants.AI_STATE_PEACEFUL
local AI_STATE_AGGRESSIVE = constants.AI_STATE_AGGRESSIVE
local AI_STATE_RAIDING = constants.AI_STATE_RAIDING
local AI_STATE_MIGRATING = constants.AI_STATE_MIGRATING
local AI_STATE_ONSLAUGHT = constants.AI_STATE_ONSLAUGHT
local AI_STATE_SIEGE = constants.AI_STATE_SIEGE
local AI_STATE_GROWING = constants.AI_STATE_GROWING

local AI_UNIT_REFUND = constants.AI_UNIT_REFUND

local AI_MAX_POINTS = constants.AI_MAX_POINTS
local AI_POINT_GENERATOR_AMOUNT = constants.AI_POINT_GENERATOR_AMOUNT

local AI_MIN_STATE_DURATION = constants.AI_MIN_STATE_DURATION
local AI_MAX_STATE_DURATION = constants.AI_MAX_STATE_DURATION

local BASE_RALLY_CHANCE = constants.BASE_RALLY_CHANCE
local BONUS_RALLY_CHANCE = constants.BONUS_RALLY_CHANCE

local MINIMUM_AI_POINTS = constants.MINIMUM_AI_POINTS

local K_NO_ACTIVE_NESTS = constants.K_NO_ACTIVE_NESTS
local K_TOO_LOW_ACTIVE_NESTS = constants.K_TOO_LOW_ACTIVE_NESTS
local K_LOW_ACTIVE_NESTS = constants.K_LOW_ACTIVE_NESTS

-- AI state planner (same probabilities as the former if/else chain).
-- The temperament selects a band. In the band the first rule whose roll limit (lt) and requirement (req) pass
-- picks the first state of its chain whose requirement passes; the last state of a chain has none.
-- Requirements: siege, raid (AI toggles), grow (bases can grow), migr (migration on),
-- arnLow (fewer than 1000 active raid nests), strong (more than 70 active nests or any retribution).
local ONLY_AGGRESSIVE = {{AI_STATE_AGGRESSIVE}}
local ONLY_ONSLAUGHT = {{AI_STATE_ONSLAUGHT}}
local ONLY_SIEGE = {{AI_STATE_SIEGE}}
local ONLY_RAIDING = {{AI_STATE_RAIDING}}
local ONLY_MIGRATING = {{AI_STATE_MIGRATING}}
local ONLY_GROWING = {{AI_STATE_GROWING}}
local RAID_OR_AGGRESSIVE = {{AI_STATE_RAIDING, "raid"}, {AI_STATE_AGGRESSIVE}}
local SIEGE_RAID_ONSLAUGHT = {{AI_STATE_SIEGE, "siege"}, {AI_STATE_RAIDING, "raid"}, {AI_STATE_ONSLAUGHT}}
local RAID_SIEGE_ONSLAUGHT = {{AI_STATE_RAIDING, "raid"}, {AI_STATE_SIEGE, "siege"}, {AI_STATE_ONSLAUGHT}}
local RAID_SIEGE_AGGRESSIVE = {{AI_STATE_RAIDING, "raid"}, {AI_STATE_SIEGE, "siege"}, {AI_STATE_AGGRESSIVE}}

local BAND_MIDDLE = {	-- 0.4 - 0.6, with or without migration
    {lt = 0.6, chain = ONLY_AGGRESSIVE},
    {lt = 0.65, req = "siege", chain = ONLY_SIEGE},
    {chain = {{AI_STATE_MIGRATING, "migr"}, {AI_STATE_AGGRESSIVE}}}
}
local BAND_HOT = {	-- 0.6 - 0.8, with or without migration
    {lt = 0.4, chain = ONLY_AGGRESSIVE},
    {lt = 0.6, chain = ONLY_ONSLAUGHT},
    {lt = 0.8, chain = RAID_OR_AGGRESSIVE},
    {chain = ONLY_AGGRESSIVE}
}

local STATE_BANDS = {
    {upTo = 0.05,
        migration = {
            {lt = 0.7, req = "siege", chain = ONLY_SIEGE},
            {chain = ONLY_MIGRATING}},
        noMigration = {
            {lt = 0.85, chain = ONLY_AGGRESSIVE},
            {chain = RAID_OR_AGGRESSIVE}}},
    {upTo = 0.20,
        migration = {
            {lt = 0.4, req = "siege", chain = ONLY_SIEGE},
            {lt = 0.6, req = "raid", chain = ONLY_RAIDING},
            {chain = ONLY_MIGRATING}},
        noMigration = {
            {lt = 0.2, req = "siege", chain = ONLY_SIEGE},
            {lt = 0.95, chain = ONLY_AGGRESSIVE},
            {chain = RAID_OR_AGGRESSIVE}}},
    {upTo = 0.4,
        migration = {
            {lt = 0.2, chain = {{AI_STATE_MIGRATING, "arnLow"}, {AI_STATE_AGGRESSIVE}}},
            {lt = 0.4, req = "raid", chain = ONLY_RAIDING},
            {lt = 0.6, req = "siege", chain = ONLY_SIEGE},
            {lt = 0.8, chain = ONLY_MIGRATING},
            {chain = {{AI_STATE_GROWING, "grow"}, {AI_STATE_MIGRATING}}}},
        noMigration = {
            {lt = 0.7, chain = ONLY_AGGRESSIVE},
            {lt = 0.8, req = "raid", chain = ONLY_RAIDING},
            {lt = 0.9, req = "grow", chain = ONLY_GROWING},
            {chain = ONLY_AGGRESSIVE}}},
    {upTo = 0.6, migration = BAND_MIDDLE, noMigration = BAND_MIDDLE},
    {upTo = 0.8, migration = BAND_HOT, noMigration = BAND_HOT},
    {upTo = 0.95,
        migration = {
            {lt = 0.2, req = "arnLow", chain = ONLY_MIGRATING},
            {lt = 0.3, chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.65, chain = RAID_SIEGE_AGGRESSIVE},
            {lt = 0.85, chain = ONLY_ONSLAUGHT},
            {chain = ONLY_AGGRESSIVE}},
        noMigration = {
            {lt = 0.15, chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.3, req = "strong", chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.6, chain = {{AI_STATE_RAIDING, "raid"}, {AI_STATE_GROWING, "grow"}, {AI_STATE_SIEGE, "siege"}, {AI_STATE_AGGRESSIVE}}},
            {lt = 0.85, chain = ONLY_ONSLAUGHT},
            {chain = ONLY_AGGRESSIVE}}},
    {upTo = nil,	-- 0.95 and above
        migration = {
            {lt = 0.3, req = "arnLow", chain = ONLY_MIGRATING},
            {lt = 0.10, req = "grow", chain = ONLY_GROWING},
            {lt = 0.3, chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.65, chain = RAID_SIEGE_ONSLAUGHT},
            {lt = 0.85, chain = ONLY_ONSLAUGHT},
            {chain = ONLY_AGGRESSIVE}},
        noMigration = {
            {lt = 0.05, req = "grow", chain = ONLY_GROWING},
            {lt = 0.15, chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.3, req = "strong", chain = SIEGE_RAID_ONSLAUGHT},
            {lt = 0.65, chain = RAID_SIEGE_ONSLAUGHT},
            {lt = 0.85, chain = ONLY_ONSLAUGHT},
            {chain = ONLY_AGGRESSIVE}}}
}

-- scratch table, filled before every pickPlannedState call
local stateRuleContext = {}

local function pickPlannedState(temperament, migration, roll, ctx)
    local band = STATE_BANDS[#STATE_BANDS]
    for i = 1, #STATE_BANDS - 1 do
        if temperament < STATE_BANDS[i].upTo then
            band = STATE_BANDS[i]
            break
        end
    end
    local rules = (migration and band.migration) or band.noMigration
    for i = 1, #rules do
        local rule = rules[i]
        if ((not rule.lt) or (roll < rule.lt)) and ((not rule.req) or ctx[rule.req]) then
            local chain = rule.chain
            for c = 1, #chain do
                local option = chain[c]
                if (not option[2]) or ctx[option[2]] then
                    return option[1]
                end
            end
        end
    end
    return AI_STATE_AGGRESSIVE	-- not reached: every rule list ends with an unconditional rule
end
aiPlanning.pickPlannedState = pickPlannedState


-- imported functions

local randomTickEvent = mathUtils.randomTickEvent

local linearInterpolation = mathUtils.linearInterpolation

local mFloor = math.floor

local mRandom = math.random

local mMax = math.max
local mMin = math.min

-- module code

local function getTimeStringFromTick(tick)

    local tickToSeconds = tick / 60

    local days = math.floor(tickToSeconds / 86400)
    local hours = math.floor((tickToSeconds % 86400) / 3600)
    local minutes = math.floor((tickToSeconds % 3600) / 60)
    local seconds = math.floor(tickToSeconds % 60)
    return days .. "d " .. hours .. "h " .. minutes .. "m " .. seconds .. "s"
end

local function getEvoAI(universe, evolution_factor, tick)
    if universe.agressiveStart then
        return mMax(evolution_factor,mMin(0.3, 0.1 + 0.2 * tick / 216000))	-- 432000 = 60*60*60
    end
    return evolution_factor
end

local function getMaxActiveRaidNests(universe)
    local activeRaidNests = 0
    for mapId, map in pairs(universe.maps) do
        if map and not map.suspended then
            activeRaidNests = mMax(activeRaidNests, map.activeRaidNests)
        end
    end
    return activeRaidNests
end

local function planningUniverseMap(map, tick, maxRaidNests)
    local universe = map.universe
    local evo = game.forces.enemy.get_evolution_factor(map.surface)
    local evolution_factor = getEvoAI(universe, evo, tick)
    local maxPoints = mMax(AI_MAX_POINTS * evolution_factor, MINIMUM_AI_POINTS)
    map.maxPoints = maxPoints

    local attackWaveMaxSize = config.getAttackWaveMaxSize(universe)
    map.rallyThreshold = BASE_RALLY_CHANCE + (mMin(evolution_factor, 0.3) * BONUS_RALLY_CHANCE)
    local vengefulnessModifier = (universe.vengenceProbabilityPercent or settings.global["rampantFixed--vengenceProbabilityPercent"].value)*25	-- 0.04 is default
    if vengefulnessModifier ~= 1 then
        map.rallyThreshold = map.rallyThreshold * vengefulnessModifier
    end
    map.formSquadThreshold = mMax((0.35 * evolution_factor), 0.1)
    local thresholdKf = 1 / mMin((1 + map.retribution*0.01), 2.5)
    map.raiding_minimum_base_threshold = mFloor(RAIDING_MINIMUM_BASE_THRESHOLD * thresholdKf)
    map.no_pollution_attack_threshold = mFloor(NO_POLLUTION_ATTACK_THRESHOLD * thresholdKf)

    local newWaveSize
    local evoForMaxWaveSize = mMin(evolution_factor / (universe.attackWaveMaxSizeEvoPercent * 0.01), 1)
    newWaveSize = mMin(mMax(attackWaveMaxSize * (evoForMaxWaveSize ^ 1.4), maxRaidNests*0.02), attackWaveMaxSize)
    map.attackWaveSize = newWaveSize + mMin(mFloor(map.retribution*0.1), 25)
    if (map.attackWaveSize < 2) then
        map.attackWaveSize = 2
    end
    newWaveSize = config.getAttackWaveSize(map)	-- if universe.externalControlValues.attackWaveSize defined, then use this value

    ----------
    local aiDifficultySquadCostModifier
    if universe.aiDifficulty == "Hard" then
        aiDifficultySquadCostModifier = 1 + mMax(newWaveSize / attackWaveMaxSize - 0.5, 0)*0.5
    else
        aiDifficultySquadCostModifier = 1 + mMax(newWaveSize / attackWaveMaxSize - 0.3, 0)*2
    end
    aiDifficultySquadCostModifier = aiDifficultySquadCostModifier * mMax(0.99^(mFloor(map.retribution*0.1)), 0.5)
    map.finalSquadCost = mFloor(constants.AI_SQUAD_COST * aiDifficultySquadCostModifier)
    map.finalVengenceSquadCost = mFloor(constants.AI_VENGENCE_SQUAD_COST * aiDifficultySquadCostModifier)
    ----------

    map.attackWaveDeviation = (newWaveSize * 0.333)
    map.attackWaveUpperBound = newWaveSize + (newWaveSize * 0.35)

    map.settlerWaveSize = linearInterpolation(evolution_factor ^ 1.66667,
                                                   universe.expansionMinSize,
                                                   universe.expansionMaxSize)
    map.settlerWaveDeviation = (map.settlerWaveSize * 0.33)

    map.kamikazeThreshold = NO_RETREAT_BASE_PERCENT + (evolution_factor * NO_RETREAT_EVOLUTION_BONUS_MAX)

end

function aiPlanning.planningUniverse(universe, tick)
    local maxRaidNests = getMaxActiveRaidNests(universe)
    for mapId, map in pairs(universe.maps) do
        if map and not map.suspended then
            planningUniverseMap(map, tick, maxRaidNests)
        end
    end
end


function aiPlanning.updateBasesToGrow(map, tick, ingnoreGrowingState)
    local universe = map.universe
    local basesToGrowSize = 0
    universe.growingBasesIterator = nil
    for baseId, base in pairs (map.basesToGrow) do
        if (not base) or (not base.forcedGrowthTick) or (base.forcedGrowthTick < tick) then
            universe.growingBases[baseId] = nil
        end
        basesToGrowSize = basesToGrowSize + 1
    end
    if (basesToGrowSize > 0) and ((map.state == AI_STATE_GROWING) or ingnoreGrowingState) then
        local growCnt = mRandom(mMin(basesToGrowSize, 2), mMin(basesToGrowSize, 4))
        local growIndexes = mathUtils.getRandomElementIndexes(map.basesToGrow, growCnt)
        for i = 1, #growIndexes do
            local baseId = growIndexes[i]
            universe.growingBases[baseId] = {tick = tick}
         end
     end
end

local function endTruce(map, siegeAIToggle, raidAIToggle)
    if siegeAIToggle then
        map.state = AI_STATE_SIEGE
    elseif raidAIToggle then
        map.state = AI_STATE_RAIDING
    else
        map.state = AI_STATE_GROWING
    end
    -- Paranoidal: no "truce over" on a peaceful map (no enemy bases, nobody to attack).
    if map.surface.name ~= "nauvis" and not peacefulMap.active() then
        game.print({"description.rampantFixed--peacefullModeEndNotification", map.surface.name})
    end
end

local function planningMap(map, tick)
    local activeRaidNests = map.activeRaidNests
    local activeNests =	map.activeNests
    local universe = map.universe

    local evo = game.forces.enemy.get_evolution_factor(map.surface)
    local evolution_factor = getEvoAI(universe, evo, tick)

    local activeRaidNests_evo = activeRaidNests +  mMin(mFloor(evolution_factor*50), 30)

    local noActiveNests = (activeNests < mFloor(activeRaidNests_evo/K_NO_ACTIVE_NESTS))
    local tooLowActiveNests = (activeNests < mFloor(activeRaidNests_evo/K_TOO_LOW_ACTIVE_NESTS))
    local lowActiveNests = (activeNests < mFloor(activeRaidNests_evo/K_LOW_ACTIVE_NESTS))
    local activeNestsModified = mMax(mMin(map.retribution, 1)*60,  activeNests)


    if not map.state then
        map.state = AI_STATE_AGGRESSIVE
    end

    local maxPoints = map.maxPoints
    local maxOverflowPoints = maxPoints * 3
    local points

    if not (map.state == AI_STATE_PEACEFUL) then
        points = mMin(evolution_factor, 1)*100 + (activeNestsModified * 2) + mMin(evolution_factor*100, activeRaidNests)*0.1
        if (map.temperament < 0.05)	then	-- settlers cost a lot AP
            points = points + 180
        elseif map.temperament > 0.95 then
            points = points + 120
        elseif (map.temperament < 0.25) or (map.temperament > 0.75) then
            points = points + 90
        elseif (map.temperament < 0.40) or (map.temperament > 0.60) then
            points = points + 60
        end
        if points > 1200 then
            points = 1200
        end

        if (map.state == AI_STATE_ONSLAUGHT) then
            points = points * 2
        end

        if (map.pointsTick) and (tick > map.pointsTick) then
            points = math.floor(points * universe.aiPointsScaler * ((tick - map.pointsTick)/360))*0.1
            if map.supressionData and (map.supressionData.supressionEndTick > tick) and (map.supressionData.supressionType > 0) then
                points = math.floor(points*0.3)
            end
        else
            points = 0
        end
    else
        points = 0
    end

    map.pointsTick = tick
    local currentPoints = map.points
    if (currentPoints < maxPoints) then
        map.points = currentPoints + points
    end
    if (currentPoints > maxOverflowPoints) then
        map.points = maxOverflowPoints
    end


    local mapState = map.state
    local mapStateChanged = false
    local resetNextStateTick = true
    local siegeAIToggle = (universe.siegeAIToggle and map.hasNonmoddedBiters)
    local enabledMigration = (universe.enabledMigration and map.hasNonmoddedBiters)

    --------------------
    local truce, _, truceEndTick = aiPredicates.truceInfo(map, tick, evo)
    if truce then
        map.truceEndTick = truceEndTick
        if map.state ~= AI_STATE_PEACEFUL then
            map.state = AI_STATE_PEACEFUL
            map.stateTick = mMax(truceEndTick, tick + 3600)
            mapStateChanged = true
            resetNextStateTick = false
            map.points = 400
        elseif map.stateTick <= tick then
            map.stateTick = mMax(truceEndTick, tick + 3600)
        end
    elseif map.state == AI_STATE_PEACEFUL then
        endTruce(map, siegeAIToggle, universe.raidAIToggle)
        mapStateChanged = true
    end
    --------------------

    aiBrain.field.syncTruce(map, tick, map.surface.peaceful_mode or map.state == AI_STATE_PEACEFUL)
    if not mapStateChanged then
        if universe.aiNocturnalMode
            and siegeAIToggle
            and (map.stateTick <= tick)
            then
            local switchToSiege = false
            if map.temperament < 0.8 then
                if (map.surface.darkness < 0.65)	 --- if daytime and aiNocturnalMode...
                    and ((activeRaidNests > 0) or (activeNests > 0))
                    then
                    switchToSiege = true
                elseif(universe.squadCount >= (universe.AI_MAX_SQUAD_COUNT*0.7))
                    and (mRandom() < 0.5) then
                    switchToSiege = true
                end
            end
            if switchToSiege then
                map.state = AI_STATE_SIEGE
                mapStateChanged = true
                resetNextStateTick = true
            end
        end
    end

    if not mapStateChanged then
        if (map.stateTick <= tick) then
            --
            local basesToGrowCnt = table_size(map.basesToGrow)
            --
            local roll = mRandom()
            if (evo < constants.highEvo) and (basesToGrowCnt > 0) and (mRandom() < 0.13) and (tick>36000) then	-- dont use "roll" variable here
                map.state = AI_STATE_GROWING
            else
                local ctx = stateRuleContext
                ctx.siege = siegeAIToggle
                ctx.raid = universe.raidAIToggle
                ctx.grow = (basesToGrowCnt > 0)
                ctx.migr = enabledMigration
                ctx.arnLow = (activeRaidNests < 1000)
                ctx.strong = (activeNests > 70) or (map.retribution >= 1)
                map.state = pickPlannedState(map.temperament, enabledMigration, roll, ctx)
                if not universe.classicAI then
                    -- learning: a state whose squads keep failing is often replaced by a better one
                    map.state = aiBrain.adjustPlannedState(map, map.state, ctx, tick)
                end
            end



            -- post-processing
            roll = mRandom()
            if map.state == AI_STATE_ONSLAUGHT then
                if activeNests< 70 and (map.retribution < 1)  then
                    map.state = AI_STATE_AGGRESSIVE
                end
            elseif map.state == AI_STATE_SIEGE then
                -- if tick<=216000 or ((not lowActiveNests) and (activeRaidNests< 40)) then		-- no siege if 1'st hour (60*60*60)
                    -- if universe.raidAIToggle and (roll<0.5) then
                        -- map.state = AI_STATE_RAIDING
                    -- else
                        -- map.state = AI_STATE_AGGRESSIVE
                    -- end
                -- end
            else
                if siegeAIToggle and (tick>216000) then
                    if (map.state == AI_STATE_MIGRATING) and lowActiveNests then
                         map.state = AI_STATE_SIEGE
                    elseif (map.state == AI_STATE_AGGRESSIVE) and (
                        (noActiveNests or (tooLowActiveNests and (roll<0.3)) or (lowActiveNests and (roll< (0.05 + mMin(0.1,activeRaidNests*0.00005)))   ))
                        ) then
                         map.state = AI_STATE_SIEGE
                    end
                end
                if (universe.raidAIToggle) then
                    if (map.state == AI_STATE_AGGRESSIVE)
                    and (
                        ((activeNests == 0) and (activeRaidNests > 0))
                        or tooLowActiveNests
                        or ((map.points>=maxPoints*0.9) and ((roll> 0.3) and (roll< 0.6)))
                        )
                    then
                        map.state = AI_STATE_RAIDING
                    end
                end
            end

            if (map.retribution < 1) and (map.state == AI_STATE_ONSLAUGHT) and (mapState == AI_STATE_ONSLAUGHT) then
                if universe.raidAIToggle then
                    map.state = AI_STATE_RAIDING
                else
                    map.state = AI_STATE_AGGRESSIVE
                end
            end
            ------
            mapStateChanged = true
        end
    end

    if mapStateChanged then
        if (map.state == AI_STATE_SIEGE) or (map.state == AI_STATE_MIGRATING) then
            map.canMigrateTick = game.tick
            map.resourceSettleTick = mMin(game.tick + 3600*5, map.resourceSettleTick)
        end
        if (map.state == AI_STATE_SIEGE) then
            map.siegeTick = tick + 2 * 60*60*60
        end
        map.squadsGenerated = 0
        map.destroyPlayerBuildings = 0
        map.lostEnemyUnits = 0
        map.lostEnemyBuilding = 0
        map.rocketLaunched = 0
        map.builtEnemyBuilding = 0
        map.ionCannonBlasts = 0
        map.artilleryBlasts = 0

        if evo >= constants.highEvo then
            aiPlanning.updateBasesToGrow(map, tick, true)
        else
            aiPlanning.updateBasesToGrow(map, tick, false)
        end
        if resetNextStateTick then
            map.stateTick = randomTickEvent(tick, AI_MIN_STATE_DURATION, AI_MAX_STATE_DURATION)
        end
    elseif map.stateTick < tick then
        if resetNextStateTick then
            map.stateTick = randomTickEvent(tick, AI_MIN_STATE_DURATION, AI_MAX_STATE_DURATION)
        end
    end

    if universe.printAIStateChanges and (game.tick % 3600 == 0) then
        game.print(map.surface.name .. ": состояние ИИ: " .. chatNames.state(map.state) .. ", следующая смена состояния через " .. string.format("%.2f", (map.stateTick - tick) / (60*60)) .. " мин. на отметке " .. getTimeStringFromTick(map.stateTick) .. " игрового времени")
    end
end

local function temperamentPlanner(map)
    local destroyPlayerBuildings = map.destroyPlayerBuildings
    local lostEnemyUnits = map.lostEnemyUnits
    local lostEnemyBuilding = map.lostEnemyBuilding
    local builtEnemyBuilding = map.builtEnemyBuilding
    local ionCannonBlasts = map.ionCannonBlasts
    local artilleryBlasts = map.artilleryBlasts
    local activeNests = map.activeNests
    local activeRaidNests = map.activeRaidNests

    local currentTemperament = map.temperamentScore
    local delta = 0

    local universe = map.universe

    local evoK
    local evolutionLevel = game.forces.enemy.get_evolution_factor(map.surface)
    if evolutionLevel < 0.3 then
         evoK = 0.025
    elseif evolutionLevel < 0.5 then
         evoK = 0.0125
    elseif evolutionLevel < 0.7 then
         evoK = 0.00625
    elseif evolutionLevel < 0.9 then
         evoK = 0.003125
    elseif evolutionLevel < 0.95 then
         evoK = 0.0015625
    else
         evoK = 0.00078125
    end
    local balancingK = 0.5
    local attackWaveSize = config.getAttackWaveSize(map)
    if attackWaveSize > 0 then
        evoK = balancingK * evoK
    end
    if universe.aiPointsScaler > 1 then
        evoK = evoK / universe.aiPointsScaler
    end
    if attackWaveSize > 75 then
        evoK = evoK * (75 / attackWaveSize)
    end
    local LEU_evo =	lostEnemyUnits * evoK

    -- local AN = mMax(activeNests - destroyPlayerBuildings*0.5 - lostEnemyBuilding*1.5 - LEU_evo, 0)
    local AN = activeNests
    local newTemp
    local ARN_AN = 0
    if AN == 0 then
        ARN_AN = 1000
    else
        ARN_AN = (activeRaidNests)/AN
    end
    if ARN_AN>=1000 then
        newTemp = 0
    elseif ARN_AN >= K_NO_ACTIVE_NESTS then		-- 40 - 1000
        local percent = (ARN_AN - K_NO_ACTIVE_NESTS) / (1000 - K_NO_ACTIVE_NESTS)
        newTemp = linearInterpolation(percent, 0.05, 0)	-- ARN_AN = 40 =>0.05, ARN_AN = 1000 => 0
    elseif ARN_AN >= K_TOO_LOW_ACTIVE_NESTS then	-- 20 - 40
        local percent = (ARN_AN - K_TOO_LOW_ACTIVE_NESTS) / (K_NO_ACTIVE_NESTS - K_TOO_LOW_ACTIVE_NESTS)
        newTemp = linearInterpolation(percent, 0.2, 0.05)
    elseif ARN_AN >= K_LOW_ACTIVE_NESTS then		-- 10 - 20
        local percent = (ARN_AN - K_LOW_ACTIVE_NESTS) / (K_TOO_LOW_ACTIVE_NESTS - K_LOW_ACTIVE_NESTS)
        newTemp = linearInterpolation(percent, 0.7, 0.2)
    elseif ARN_AN >= (K_LOW_ACTIVE_NESTS*0.5) then	-- 5 - 10
        local percent = (ARN_AN - (K_LOW_ACTIVE_NESTS*0.5)) / (K_LOW_ACTIVE_NESTS-(K_LOW_ACTIVE_NESTS*0.5))
        newTemp = linearInterpolation(percent, 0.95, 0.7)
    elseif ARN_AN >= 1 then	-- 1 - 5
        local percent = (ARN_AN - 1) / ((K_LOW_ACTIVE_NESTS*0.5)-1)
        newTemp = linearInterpolation(percent, 1, 0.95)
    else
        newTemp = 1
    end
    map.temperament = newTemp

    if universe.debugTemperament then
        if game.tick % 1800 == 0 then
            game.print("Статистика Rampant:")
            game.print("aN:" .. map.activeNests .. ", aRN:" .. map.activeRaidNests .. ", dPB:" .. map.destroyPlayerBuildings ..
                       ", lEU:" .. map.lostEnemyUnits .."(evoK="..evoK..", LEU_evo:"..LEU_evo.. "), lEB:" .. map.lostEnemyBuilding ..", ARN_AN:"..ARN_AN)
            game.print("темперамент: " .. map.temperament .. "-->" .. newTemp .. ", очки:" .. math.floor(map.points).."/"..math.floor(map.maxPoints).. ", состояние:" .. chatNames.state(map.state) .. ", поверхность:" .. map.surface.index .. " [" .. map.surface.name .. "]")
            game.print("aS:" .. universe.squadCount .. ", aB:" .. universe.builderCount .. ", atkSize:" .. attackWaveSize .. ", stlSize:" .. map.settlerWaveSize .. ", formGroup:" .. map.formSquadThreshold
                .. ", Rtrb = "..map.retribution)
            game.print("gTk="..game.tick..", stTk="..map.stateTick..", trEt="..map.truceEndTick..", nDAT = "..map.nextDemolisherAttackTick)
            game.print("Следующий отряд: "..tostring(map.nextSquad))
            game.print("До следующей смены состояния: " .. string.format("%.2f", (map.stateTick - game.tick) / (60*60)))
          end
    end
end

function aiPlanning.processMapAIs(universe, tick)
    aiPlanning.planningUniverse(universe, tick)

    local mapId = universe.processMapAIIterator
    local map
    if not mapId then
        mapId, map = next(universe.maps, nil)
    else
        map = universe.maps[mapId]
    end

    local mapCnt = 0
    while mapId do
        if map then
            if not map.suspended then
                planningMap(map, tick)
                temperamentPlanner(map)
            end
        end
        mapId, map = next(universe.maps, mapId)
        mapCnt = mapCnt + 1
        if (mapCnt>=15) then
            break
        end
    end

    universe.processMapAIIterator = mapId
end

aiPlanningG = aiPlanning
return aiPlanning
