if (aiAttackWaveG) then
    return aiAttackWaveG
end
local aiAttackWave = {}

-- imports

local constants = require("legacy/libs/Constants")
local mapUtils = require("legacy/libs/MapUtils")
local aiPredicates = require("legacy/libs/AIPredicates")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
local unitGroupUtils = require("legacy/libs/UnitGroupUtils")
local movementUtils = require("legacy/libs/MovementUtils")
local mathUtils = require("legacy/libs/MathUtils")
local config = require("legacy/config")
local scoreChunks = require("legacy/libs/ScoreChunks")
local aiBrain = require("legacy/libs/AIBrain")
local field = aiBrain.field
local unitUtils = require("legacy/libs/UnitUtils")
local isForeign = require("legacy/libs/ForeignEnemies").isForeign

local TACTICS = aiBrain.TACTICS


-- constants

local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local RESOURCE_PHEROMONE = constants.RESOURCE_PHEROMONE

local AGGRESSIVE_CAN_ATTACK_WAIT_MAX_DURATION = constants.AGGRESSIVE_CAN_ATTACK_WAIT_MAX_DURATION
local AGGRESSIVE_CAN_ATTACK_WAIT_MIN_DURATION = constants.AGGRESSIVE_CAN_ATTACK_WAIT_MIN_DURATION

local AI_SETTLER_COST = constants.AI_SETTLER_COST
local AI_VENGENCE_SQUAD_COST = constants.AI_VENGENCE_SQUAD_COST
local AI_STATE_AGGRESSIVE = constants.AI_STATE_AGGRESSIVE
local AI_STATE_GROWING = constants.AI_STATE_GROWING

local COOLDOWN_RALLY = constants.COOLDOWN_RALLY

local CHUNK_ALL_DIRECTIONS = constants.CHUNK_ALL_DIRECTIONS

local CHUNK_SIZE = constants.CHUNK_SIZE

local RALLY_CRY_DISTANCE = constants.RALLY_CRY_DISTANCE

local AI_STATE_SIEGE = constants.AI_STATE_SIEGE
local AI_STATE_MIGRATING = constants.AI_STATE_MIGRATING
local AI_STATE_RAIDING = constants.AI_STATE_RAIDING

local SQUAD_BUILDING = constants.SQUAD_BUILDING

-- imported functions

local randomTickEvent = mathUtils.randomTickEvent

local mRandom = math.random
local mMax = math.max
local mMin = math.min
local mFloor = math.floor
local mCeil = math.ceil

local positionFromDirectionAndChunk = mapUtils.positionFromDirectionAndChunk

local getPassable = chunkPropertyUtils.getPassable
local getNestCount = chunkPropertyUtils.getNestCount
local getRaidNestActiveness = chunkPropertyUtils.getRaidNestActiveness
local getNestActiveness = chunkPropertyUtils.getNestActiveness
local getRallyTick = chunkPropertyUtils.getRallyTick
local setRallyTick = chunkPropertyUtils.setRallyTick

local gaussianRandomRange = mathUtils.gaussianRandomRange

local getNeighborChunks = mapUtils.getNeighborChunks
local getChunkByXY = mapUtils.getChunkByXY
local scoreNeighborsForFormation = movementUtils.scoreNeighborsForFormation
local scoreNeighborsForResource = movementUtils.scoreNeighborsForResource
local createSquad = unitGroupUtils.createSquad
local attackWaveScaling = config.attackWaveScaling
local settlerWaveScaling = config.settlerWaveScaling
local getAttackWaveMaxSize = config.getAttackWaveMaxSize

local validSiegeLocation = scoreChunks.validSiegeLocation
local validSettlerLocation = scoreChunks.validSettlerLocation
local validUnitGroupLocation = scoreChunks.validUnitGroupLocation

local scoreUnitGroupLocation = scoreChunks.scoreUnitGroupLocation
local scoreSiegeLocation = scoreChunks.scoreSiegeLocation
local scoreSettlerLocation = scoreChunks.scoreSettlerLocation

-- module code

local function attackWaveValidCandidate(chunk, map)
    local isValid = getNestActiveness(map, chunk)
    if (map.state == AI_STATE_RAIDING) or (map.state == AI_STATE_SIEGE) or (map.state == AI_STATE_MIGRATING) then
        isValid = isValid + getRaidNestActiveness(map, chunk)
    end
    return (isValid > 0)
end

-- + !КДА
local function getFreeNeighborChunks(neighborChunks, map)
    local freeChunks = 0
    for x=1,8 do
        local neighborChunk = neighborChunks[x]
        if (neighborChunk ~= -1)
        and (getPassable(map, neighborChunk) == CHUNK_ALL_DIRECTIONS)
        and (getNestCount(map, neighborChunk) == 0)
        then
            freeChunks = freeChunks + 1
        end
    end
    return freeChunks
end
-- - !КДА

local function visitPattern(o, cX, cY, distance)
    local startX
    local endX
    local stepX
    local startY
    local endY
    local stepY
    if (o == 0) then
        startX = cX - distance
        endX = cX + distance
        stepX = 32
        startY = cY - distance
        endY = cY + distance
        stepY = 32
    elseif (o == 1) then
        startX = cX + distance
        endX = cX - distance
        stepX = -32
        startY = cY + distance
        endY = cY - distance
        stepY = -32
    elseif (o == 2) then
        startX = cX - distance
        endX = cX + distance
        stepX = 32
        startY = cY + distance
        endY = cY - distance
        stepY = -32
    elseif (o == 3) then
        startX = cX + distance
        endX = cX - distance
        stepX = -32
        startY = cY - distance
        endY = cY + distance
        stepY = 32
    end
    return startX, endX, stepX, startY, endY, stepY
end

function aiAttackWave.rallyUnits(chunk, map, tick)
    if ((tick - getRallyTick(map, chunk) > COOLDOWN_RALLY) and (map.points >= AI_VENGENCE_SQUAD_COST)) then
        setRallyTick(map, chunk, tick)
        local cX = chunk.x
        local cY = chunk.y
        local startX, endX, stepX, startY, endY, stepY = visitPattern(tick % 4, cX, cY, RALLY_CRY_DISTANCE)
        local vengenceQueue = map.vengenceQueue
        for x=startX, endX, stepX do
            for y=startY, endY, stepY do
                if (x ~= cX) and (y ~= cY) then
                    local rallyChunk = getChunkByXY(map, x, y)
                    if (rallyChunk ~= -1) and (getNestCount(map, rallyChunk) > 0) then
                        local count = vengenceQueue[rallyChunk]
                        if not count then
                            count = 0
                            vengenceQueue[rallyChunk] = count
                        end
                        vengenceQueue[rallyChunk] = count + 1
                    end
                end
            end
        end

        return true
    end
end

-- New squad next to the chunk in the given direction (nil if there is no room)
local function placeSquad(map, chunk, squadDirection, settlers)
    local squadPosition = map.surface.find_non_colliding_position("chunk-scanner-squad-rampant",
                                                                  positionFromDirectionAndChunk(squadDirection,
                                                                                                chunk,
                                                                                                map.universe.position,
                                                                                                0.98),
                                                                  CHUNK_SIZE,
                                                                  4,
                                                                  true)
    if not squadPosition then
        return nil
    end
    local origin = map.universe.position
    local x,y = origin.x,origin.y
    local group = unitGroupUtils.tryCreate(map, squadPosition)
    origin.x,origin.y = x,y -- a nested strike used the same placement buffer
    if not group then return end
    if mapUtils.getChunkByXY(map, chunk.x, chunk.y) ~= chunk then group.destroy(); return end
    return createSquad(squadPosition, map, group, settlers), squadPosition
end

-- Commands up to unitCount nearby units to join the squad; returns the number of units found
local function fillSquad(map, squad, unitCount)
    local universe = map.universe
    universe.formGroupCommand.group = squad.group
    universe.formCommand.unit_count = unitCount
    return map.surface.set_multi_command(universe.formCommand)
end

local function dropSquad(squad)
    if squad.group.valid and not squad.map.universe.groupNumberToSquad[squad.groupNumber] then
        squad.group.destroy()
    end
end

-- A synchronous group listener can use createSquad_ExtCtrl, spending the
-- balance, the last slot or this very nest. Recheck after creation and
-- recruitment without rerolling or changing the price of an admitted group.
local function keepSlot(map,squad,source,price,limit,gate)
    local u=map.universe
    if squad.group.valid and not u.groupNumberToSquad[squad.groupNumber]
        and map.surface.valid and u.maps[map.surface.index]==map
        and (gate or aiPredicates.attackAllowed)(map,game.tick)
        and (not price or map.points>=price) and (not limit or u.squadCount<limit)
        and (not source or game.tick>=(source.nextSquadTick or 0))
        and (not squad.settlers or u.builderCount<u.AI_MAX_BUILDER_COUNT) then return true end
    dropSquad(squad)
    return false
end

local function printSpending(map, cost, label, position)
    if map.universe.aiPointsPrintSpendingToChat then
        game.print(map.surface.name .. ": Очки: -" .. cost .. ". [" .. label .. "] Всего: " .. string.format("%.2f", map.points) .. " [gps=" .. position.x .. "," .. position.y .. "," .. map.surface.name .. "]")
    end
end

function aiAttackWave.formSettlers(map, chunk)
    if chunk.nextSquadTick and (chunk.nextSquadTick > game.tick) then
        return false
    end

    local universe = map.universe
    local squadCreated = false

    if (universe.builderCount < universe.AI_MAX_BUILDER_COUNT) and
        (mRandom() < map.formSquadThreshold) and
        ((map.points - AI_SETTLER_COST) > 0)
    then
        local neighborChunks = getNeighborChunks(map, chunk.x, chunk.y)
        -- single nests have priority
        local FreeNeighborChunks = getFreeNeighborChunks(neighborChunks, map)		-- number of non-settled chunks
        local settleRoll= 1/(mMax(9-FreeNeighborChunks, 1)) -- 8 = 1, 7 - 50%, 6 - 25%, 5 = 12% ...
        local settlerType = "Settler"

        if (map.state == AI_STATE_SIEGE) or (universe.siegeAIToggle and (mRandom() <= 0.1)) then
            settlerType = "Siege"
        end

        if (settlerType == "Siege") then
            local siegeRoll
            local pheromones = chunk[BASE_DETECTION_PHEROMONE]
            if pheromones > map.no_pollution_attack_threshold then
                siegeRoll = 1
            else
                if map.activeRaidNests < 5 then
                    siegeRoll = 1
                elseif map.activeRaidNests < 10 then
                    siegeRoll = 0.5
                else
                    siegeRoll = 0.05
                end
                if pheromones > map.raiding_minimum_base_threshold then
                    siegeRoll = mMax(siegeRoll, (pheromones - map.raiding_minimum_base_threshold)/(map.no_pollution_attack_threshold - map.raiding_minimum_base_threshold))
                elseif pheromones == 0 then
                    siegeRoll = mMin(0.1, siegeRoll)
                end
            end
            settleRoll = settleRoll * siegeRoll
        end
        local failChance = 1 - settleRoll
        if map.points > 10000 then
            failChance = failChance ^ 3
        elseif 	map.points > 5000 then
            failChance = failChance ^ 2
        end
        if (failChance==0) or (mRandom() >= failChance) then
            local validFunction = validSettlerLocation
            local scoreFunction = scoreSettlerLocation
            if (settlerType == "Siege") then
                validFunction = validSiegeLocation
                scoreFunction = scoreSiegeLocation
            end
            local squadPath, squadDirection = scoreNeighborsForResource(chunk,
                                                                        getNeighborChunks(map, chunk.x, chunk.y),
                                                                        validFunction,
                                                                        scoreFunction,
                                                                        map)
            if (squadPath ~= -1) then
                local squad, squadPosition = placeSquad(map, chunk, squadDirection, true)
                if squad and keepSlot(map,squad,chunk,AI_SETTLER_COST) then
                    squad.maxDistance = gaussianRandomRange(universe.expansionMaxDistance * 0.5,
                                                            universe.expansionMaxDistanceDerivation,
                                                            10,
                                                            universe.expansionMaxDistance)
                    if settlerType == "Siege" then
                        squad.siege = true
                    end
                    local foundUnits = fillSquad(map, squad, settlerWaveScaling(map))
                    if (foundUnits > 0) then
                        if not keepSlot(map,squad,chunk,AI_SETTLER_COST) then return false end
                        squad.kamikaze = mRandom() < map.kamikazeThreshold
                        universe.builderCount = universe.builderCount + 1
                        local rangeKf = 1
                        if map.state == AI_STATE_MIGRATING then
                            rangeKf =  0.7 + mMin(chunk[BASE_DETECTION_PHEROMONE]/map.no_pollution_attack_threshold, 0.3)
                        end
                        local settlerCost = math.floor(AI_SETTLER_COST * rangeKf)
                        map.points = map.points - settlerCost
                        printSpending(map, settlerCost, settlerType, squadPosition)
                        universe.groupNumberToSquad[squad.groupNumber] = squad
                        map.vengenceLimiter = mMax(0, map.vengenceLimiter - 3)
                        squadCreated = true
                    else
                        squadCreated = nil
                        dropSquad(squad)
                    end
                end
            end
        end
    end

    return squadCreated
end

function aiAttackWave.formResourceSettlers(map, chunk)
    local universe = map.universe
    local settlerCost = 10
    if not universe.enabledMigration or universe.builderCount >= universe.AI_MAX_BUILDER_COUNT
            or map.points < settlerCost or not aiPredicates.attackAllowed(map, game.tick) then
        return false
    end
    if chunk.nextSquadTick and (chunk.nextSquadTick > game.tick) then
        return false
    end
    if chunk[RESOURCE_PHEROMONE] < 5000 then	-- ~10 range
        return false
    end

    local squadCreated = false

    local squadPath, squadDirection = scoreNeighborsForResource(chunk,
                                  getNeighborChunks(map, chunk.x, chunk.y),
                                  validSettlerLocation,
                                  scoreSettlerLocation,
                                  map)
    if (squadPath ~= -1) then
        local squad, squadPosition = placeSquad(map, chunk, squadDirection, true)
        if squad and keepSlot(map,squad,chunk,settlerCost) then
            squad.maxDistance = 17 * CHUNK_SIZE
            squad.siege = false

            local foundUnits = fillSquad(map, squad, 6)
            if (foundUnits > 0) then
                if not keepSlot(map,squad,chunk,settlerCost) then return false end
                squad.kamikaze = false
                universe.builderCount = universe.builderCount + 1

                map.points = map.points - settlerCost
                printSpending(map, settlerCost, "claiming resource", squadPosition)
                universe.groupNumberToSquad[squad.groupNumber] = squad
                squadCreated = true

                if (map.state == constants.AI_STATE_SIEGE) or (map.state == constants.AI_STATE_MIGRATING) then
                    map.resourceSettleTick = game.tick + 3600*5
                else
                    map.resourceSettleTick = game.tick + 3600*30	-- 30 min
                end
            else
                squadCreated = nil
                dropSquad(squad)
            end
        end
    end
    return squadCreated
end

function aiAttackWave.formVengenceSquad(map, chunk)
    if not aiPredicates.canHunt(map, game.tick) then return false end
    if chunk.nextSquadTick and (chunk.nextSquadTick > game.tick) then
        return false
    end
    local universe = map.universe
    local finalSquadCost = map.finalSquadCost
    local finalVengenceSquadCost = map.finalVengenceSquadCost
    if (universe.squadCount < universe.AI_MAX_SQUAD_COUNT) and
        ((map.points - finalVengenceSquadCost) > 0) and
        (mRandom() < map.formSquadThreshold)
    then
        local squadPath, squadDirection = scoreNeighborsForFormation(getNeighborChunks(map, chunk.x, chunk.y),
                                                                     validUnitGroupLocation,
                                                                     scoreUnitGroupLocation,
                                                                     map)
        if (squadPath ~= -1) then
            local squad, squadPosition = placeSquad(map, chunk, squadDirection)
            if squad and keepSlot(map,squad,chunk,finalVengenceSquadCost,universe.AI_MAX_SQUAD_COUNT,aiPredicates.canHunt) then
                squad.vengence = true
                squad.rabid = mRandom() < 0.03

                local foundUnits = fillSquad(map, squad, mMin(attackWaveScaling(map), getAttackWaveMaxSize(universe)*0.8))
                if (foundUnits > 0) then
                    if not keepSlot(map,squad,chunk,finalVengenceSquadCost,universe.AI_MAX_SQUAD_COUNT,aiPredicates.canHunt) then return false end
                    squad.kamikaze = mRandom() < map.kamikazeThreshold
                    universe.groupNumberToSquad[squad.groupNumber] = squad
                    universe.squadCount = universe.squadCount + 1
                    if (map.points < finalSquadCost*4) or (universe.aiDifficulty~="Hard") then
                        map.vengenceLimiter = map.vengenceLimiter + 1
                    else
                        map.vengenceLimiter = map.vengenceLimiter + 0.5
                    end

                    map.points = map.points - finalVengenceSquadCost
                    printSpending(map, finalVengenceSquadCost, "Vengence", squadPosition)
                    chunk.nextSquadTick = game.tick + 900	-- 15 sec
                    if aiBrain.active(universe) then
                        -- hunters do not walk one predictable line either
                        squad.noise = 0.1
                        squad.startSize = foundUnits
                    end
                else
                    dropSquad(squad)
                end
            end
        end
    end
end

local spiderUnitWeight = 4

-- squads that found too few units take nearby spider units (each counts as spiderUnitWeight units)
local function addSpiders(map, squad, scaledWaveSize, foundUnits)
    if (scaledWaveSize - foundUnits) > spiderUnitWeight and squad.group.valid then
        local placesLeft = scaledWaveSize - foundUnits
        local foundSpiders = map.surface.find_entities_filtered({
            force  = squad.group.force,
            position = map.universe.position,
            radius = 64,
            type = "spider-unit"
            })
        for _, spiderUnit in pairs(foundSpiders) do
            if spiderUnit.valid and not isForeign(spiderUnit.name)
                and unitGroupUtils.transfer(map.universe, spiderUnit, nil, squad.group) > 0 then
                squad.hasSpiders = true
                foundUnits = foundUnits + 1
                placesLeft = placesLeft - spiderUnitWeight
                if placesLeft <= 0 then break end
            end
        end
    end
    return foundUnits
end

-- extra squads of two-squad tactics (second probe, second pincer arm) and the delayed main strike
local function formTacticExtras(map, chunk, tick, tactic, firstSquad, squadDirection, unitCount, finalSquadCost, weak)
    local universe = map.universe
    local spec = TACTICS[tactic]
    local stage1 = spec.stage1
    local squads = {firstSquad}
    if stage1 and (stage1.count > 1) then
        for i = 2, stage1.count do
            local cost = mFloor(finalSquadCost * stage1.costK)
            if (universe.squadCount >= universe.AI_MAX_SQUAD_COUNT) or ((map.points - cost) < 0) then
                break
            end
            local squad, squadPosition = placeSquad(map, chunk, squadDirection)
            if not squad or not keepSlot(map,squad,nil,cost,universe.AI_MAX_SQUAD_COUNT) then break end
            local foundUnits = fillSquad(map, squad, unitCount)
            if foundUnits <= 0 then
                dropSquad(squad)
                break
            end
            if not keepSlot(map,squad,nil,cost,universe.AI_MAX_SQUAD_COUNT) then break end
            squad.kamikaze = mRandom() < map.kamikazeThreshold
            map.points = map.points - cost
            universe.squadCount = universe.squadCount + 1
            universe.groupNumberToSquad[squad.groupNumber] = squad
            squad.startSize = foundUnits
            if squad.group.is_script_driven and not squad.group.has_command then squad.unordered=true end
            if universe.colonyMind then squad.formationCost = cost end
            local actual, doctrine = aiBrain.fitTactic(tactic,stage1,foundUnits)
            aiBrain.prepareSquad(map,squad,chunk,actual,doctrine,{excludeSector=firstSquad.goalSector},tick)
            aiBrain.describeSquad(map, squad, "extra", foundUnits, squadPosition)
            printSpending(map, cost, "Squad", squadPosition)
            squads[#squads + 1] = squad
        end
    end
    if (stage1 and (stage1.approach == "pincer")) and aiBrain.heavy then
        if #squads == 2 and squads[2].tactic == "pincer" and weak then
            aiBrain.heavy.preparePincer(map,squads,chunk,tick,weak)
        else
            for _,arm in ipairs(squads) do
                aiBrain.prepareSquad(map,arm,chunk,"assault",TACTICS.assault,nil,tick)
            end
        end
    end
    if spec.followUp and firstSquad.goal and firstSquad.goal.kind == "approach" then
        local plan = {approach=spec.approach,refSector=firstSquad.goalSector}
        if tactic == "feint" then
            plan.source, plan.x, plan.y = firstSquad.groupNumber, firstSquad.goal.x, firstSquad.goal.y
            plan.diplomacy = universe.frontRevision
        end
        local queued=aiBrain.scheduleFollowUp(map,chunk,tactic,tick,plan)
        if tactic == "feint" then firstSquad.feintPlan=queued end
    end
    -- flights strike elsewhere while the ground attack is under way
    local ai = aiBrain.getMapAI(map)
    ai.escortUntil = tick + 5400
    ai.escortX = (firstSquad.goal and firstSquad.goal.x) or (chunk.x + 16)
    ai.escortY = (firstSquad.goal and firstSquad.goal.y) or (chunk.y + 16)
    if (ai.nextFlightTick > tick + 600) and ((tick - (ai.lastFlightTick or 0)) > 1800) then
        ai.nextFlightTick = tick + 600
    end
end

-- plan (optional): delayed main strike of a two-stage tactic, from aiBrain.popDueFollowUp
-- remoteInterfaceParameters.external: an attack ordered by another mod (formStrikeSquads): any nest chunk, no
-- cooldown, no cost and no effect on the attack schedule of the AI; the number of units is returned in .units
function aiAttackWave.formSquads(map, chunk, tick, remoteInterfaceParameters, plan)
    if not aiPredicates.attackAllowed(map, tick) then return false end
    local external = remoteInterfaceParameters and remoteInterfaceParameters.external
    local localAttack = not remoteInterfaceParameters and aiBrain.active(map.universe)
    local ordinary = localAttack and not plan
    if localAttack and field.held(map, chunk, tick) then return false end
    if (not plan) and (not external) and chunk.nextSquadTick and (chunk.nextSquadTick > tick) then
        return false
    end
    local universe = map.universe
    local squadCreated = false
    local squad
    local finalSquadCost = map.finalSquadCost
    local limit = not (remoteInterfaceParameters and remoteInterfaceParameters.ignoreSquadLimit) and universe.AI_MAX_SQUAD_COUNT*0.7
    if external then
        finalSquadCost = 0
    elseif remoteInterfaceParameters then
        finalSquadCost = mMin(finalSquadCost, map.points)
    end
    if (not limit or universe.squadCount<limit) and
        (external or attackWaveValidCandidate(chunk, map)) and
        (external or ((map.points - finalSquadCost) >= 0)) and
        (remoteInterfaceParameters or plan or (mRandom() < map.formSquadThreshold))
   then
        local squadPath, squadDirection = scoreNeighborsForFormation(getNeighborChunks(map, chunk.x, chunk.y),
                                                                     validUnitGroupLocation,
                                                                     scoreUnitGroupLocation,
                                                                     map)
        if (squadPath ~= -1) then
            local squadPosition
            -- No viable opposite approach: no delayed wave, recruitment or charge.
            if localAttack and plan and plan.tactic == "feint" then
                local point,sector=aiBrain.pickApproach(map,chunk,"opposite",plan.refSector)
                if not point then return false end
                plan={tactic="feint",waypoint=point,sector=sector}
            end
            local source = not plan and not external and chunk
            squad, squadPosition = placeSquad(map, chunk, squadDirection)
            if squad and keepSlot(map,squad,source,not external and finalSquadCost,limit) then
                -- tactic (new behaviour only; remote-created squads keep the old one)
                local tactic, weak
                local spec
                local breach = ordinary and field.breachFor(map, chunk, tick)
                if not remoteInterfaceParameters then
                    if breach then
                        tactic = "assault"
                    elseif plan then
                        tactic = plan.tactic
                    else
                        tactic, weak = aiBrain.chooseTactic(map, chunk, tick, config.getAttackWaveSize(map))
                    end
                    if tactic then
                        spec = TACTICS[tactic]
                        if (not plan) and spec.stage1 then
                            spec = spec.stage1
                        end
                    end
                end
                if universe.undergroundAttack and not breach and (not remoteInterfaceParameters) and aiBrain.heavyScriptsAllowed(universe)
                    and ((not tactic) or (tactic == "assault"))
                    and (map.undergroundAttackProbability > 0) and (mRandom() < map.undergroundAttackProbability)  then
                    squad.undergoundAttack = "common"
                end
                squad.rabid = mRandom() < 0.03

                local scaledWaveSize = attackWaveScaling(map)
                if (not external) and map.supressionData and (map.supressionData.supressionType >=2) and (map.supressionData.supressionEndTick >= tick) then
                    if not map.supressionData.artilleryEffectTick or (map.supressionData.artilleryEffectTick<game.tick) then
                        scaledWaveSize = math.floor(scaledWaveSize*0.5)
                        map.supressionData.supressionType = 1
                    end
                end
                local squadCost = finalSquadCost
                if spec then
                    scaledWaveSize = mMax(spec.minSize or 1, mCeil(scaledWaveSize * spec.sizeK))
                    squadCost = mFloor(finalSquadCost * spec.costK)
                end
                local unitCount = scaledWaveSize
                if remoteInterfaceParameters and remoteInterfaceParameters.size and remoteInterfaceParameters.size > 0 then
                    unitCount = remoteInterfaceParameters.size
                end

                local foundUnits = fillSquad(map, squad, unitCount)
                foundUnits = addSpiders(map, squad, scaledWaveSize, foundUnits)
                -- an ordered attack does not send a few units on a long march: below minUnits the squad is dropped
                local minUnits = (external and remoteInterfaceParameters.minUnits) or 1
                if (foundUnits >= minUnits) then
                    if not keepSlot(map,squad,source,not external and squadCost,limit) then return false end
                    squad.kamikaze = mRandom() < map.kamikazeThreshold

                    squadCreated = true
                    universe.squadCount = universe.squadCount + 1
                    universe.groupNumberToSquad[squad.groupNumber] = squad
                    if external then
                        remoteInterfaceParameters.squad = squad
                        remoteInterfaceParameters.units = foundUnits
                        return true
                    end

                    map.points = map.points - squadCost
                    map.vengenceLimiter = mMax(0, map.vengenceLimiter - 2)
                    -- A second arm belongs to this admission. A new caller does not.
                    chunk.nextSquadTick = mMax(chunk.nextSquadTick or 0,tick+1800)

                    if tactic then
                        squad.startSize = foundUnits
                        if squad.group.is_script_driven and not squad.group.has_command then squad.unordered=true end
                        if universe.colonyMind then squad.formationCost=squadCost end
                        local actual, doctrine, short = aiBrain.fitTactic(tactic,spec,foundUnits,plan)
                        local missionPlan = plan
                        if short then missionPlan=nil end
                        aiBrain.prepareSquad(map,squad,chunk,actual,doctrine,missionPlan,tick,weak)
                        if ordinary and universe.colonySurface then
                            aiBrain.colony.orders.nominate(map,squad,tick,tactic=="assault" and not breach and not squad.undergoundAttack)
                        end
                        if breach then field.useBreach(map, squad, breach, tick) end
                        aiBrain.describeSquad(map, squad, plan and "follow-up" or nil, foundUnits, squadPosition)
                        if not plan then
                            formTacticExtras(map, chunk, tick, actual, squad, squadDirection, scaledWaveSize, finalSquadCost, weak)
                        end
                    end

                    if tick and (not plan) and ((map.state == AI_STATE_AGGRESSIVE) or (map.state ==AI_STATE_GROWING)) then
                        map.squadsGenerated = (map.squadsGenerated or 0) + 1	-- this "attack-wave" only
                        local chanceForAdditionalSquad = map.activeNests/15-map.squadsGenerated
                        if universe.aiPointsScaler > 1 then
                            chanceForAdditionalSquad = chanceForAdditionalSquad + universe.aiPointsScaler - 1
                        end
                        chanceForAdditionalSquad = chanceForAdditionalSquad + map.points / 5000

                        local needMoreSuads
                        if chanceForAdditionalSquad<=0 then
                            needMoreSuads = false
                        elseif chanceForAdditionalSquad>=1 then
                            needMoreSuads = true
                        else
                            needMoreSuads = (mRandom()<=chanceForAdditionalSquad)
                        end
                        if not needMoreSuads then
                            map.squadsGenerated = 0

                            map.canAttackTick = randomTickEvent(tick,
                                                                AGGRESSIVE_CAN_ATTACK_WAIT_MIN_DURATION,
                                                                AGGRESSIVE_CAN_ATTACK_WAIT_MAX_DURATION)
                        end
                    end
                    if ordinary then field.launch(map, chunk, tick) end
                    printSpending(map, squadCost, "Squad", squadPosition)
                else
                    squadCreated = nil
                    dropSquad(squad)
                end
            end
        end
    end
    if remoteInterfaceParameters then
        if squadCreated then
            remoteInterfaceParameters.squad = squad
        end
    end
    return squadCreated
end

-- Reforged Paranoidal: an attack ordered by another mod (remote strikePosition_ExtCtrl; Big Monsters swarms and
-- rocket silo attacks through mferrari_lib CallFrenzyAttack). Was hundreds of single units commanded one by one;
-- now ordinary Rampant squads (packing, retreat, scent) from the nest chunks in reach of the target, nearest first,
-- until the ordered number of units is sent: at most the attack wave size each, at most STRIKE_SQUADS squads, no
-- squad below STRIKE_MIN_UNITS units (those units stay at their nest). Each squad gets a strike goal on the target.
-- Free for the AI: no points, cooldowns or schedule changes. Returns the number of units sent.
local STRIKE_NESTS = 32         -- nearest nest chunks considered
local STRIKE_SQUADS = 20
local STRIKE_MIN_UNITS = 5
local strikeParameters = {ignoreSquadLimit = true, external = true, minUnits = STRIKE_MIN_UNITS}
function aiAttackWave.formStrikeSquads(map, position, units, searchRadius, tick)
    local px = position.x or position[1]
    local py = position.y or position[2]
    local range2 = searchRadius * searchRadius
    -- the nearest nest chunks, kept sorted by distance (no table of every nest)
    local chunks = {}
    local distances = {}
    local count = 0
    local function closer(a, ad, b, bd)
        return ad < bd or (ad == bd and (a.x < b.x or (a.x == b.x and a.y < b.y)))
    end
    local function offer(chunk, nests)
        if nests and nests > 0 and mapUtils.getChunkByXY(map, chunk.x, chunk.y) == chunk then
            local dx = chunk.x + 16 - px
            local dy = chunk.y + 16 - py
            local d2 = dx * dx + dy * dy
            if (d2 <= range2) and ((count < STRIKE_NESTS) or closer(chunk, d2, chunks[count], distances[count])) then
                if count < STRIKE_NESTS then
                    count = count + 1
                end
                local i = count
                while (i > 1) and closer(chunk, d2, chunks[i - 1], distances[i - 1]) do
                    chunks[i] = chunks[i - 1]
                    distances[i] = distances[i - 1]
                    i = i - 1
                end
                chunks[i] = chunk
                distances[i] = d2
            end
        end
    end
    local floor = math.floor
    local x0 = floor((px - searchRadius) / CHUNK_SIZE) * CHUNK_SIZE
    local x1 = floor((px + searchRadius) / CHUNK_SIZE) * CHUNK_SIZE
    local y0 = floor((py - searchRadius) / CHUNK_SIZE) * CHUNK_SIZE
    local y1 = floor((py + searchRadius) / CHUNK_SIZE) * CHUNK_SIZE
    local envelope = ((x1 - x0) / CHUNK_SIZE + 1) * ((y1 - y0) / CHUNK_SIZE + 1)
    local nests = map.chunkToNests
    if table_size(nests) <= envelope then
        for chunk, nestCount in pairs(nests) do offer(chunk, nestCount) end
    else
        for x = x0, x1, CHUNK_SIZE do
            local column = map[x]
            if column then
                for y = y0, y1, CHUNK_SIZE do
                    local chunk = column[y]
                    if chunk and nests[chunk] then offer(chunk, nests[chunk]) end
                end
            end
        end
    end
    local waveMax = mMax(STRIKE_MIN_UNITS, getAttackWaveMaxSize(map.universe))
    local parameters = strikeParameters
    local sent = 0
    local squads = 0
    for i = 1, count do
        if (units - sent < STRIKE_MIN_UNITS) or (squads >= STRIKE_SQUADS) then
            break
        end
        parameters.size = mMin(waveMax, units - sent)
        parameters.squad = nil
        parameters.units = nil
        if aiAttackWave.formSquads(map, chunks[i], tick, parameters) and parameters.squad then
            local squad = parameters.squad
            squad.goal = {x = px, y = py, kind = "strike", reach = 40, untilTick = tick + 5 * 3600}
            squad.external = true
            sent = sent + parameters.units
            squads = squads + 1
        end
    end
    parameters.squad = nil
    return sent
end

---- emulation of base building
function aiAttackWave.processNonRampantBuilders(universe, tick)
    for group, members in pairs (universe.nonRampantBuilders) do
        if not group.valid then
            local surface
            local map
            local validMembers = 0
            local newGroup
            for _, entity in pairs (members) do
                if entity.valid and (entity.type == "unit") then
                    if validMembers == 0 then
                        surface = entity.surface
                        map = universe.maps[surface.index]
                        if map then
                            newGroup = surface.create_unit_group({position=entity.position, force = entity.force})
                        end
                    end
                    if map then
                        newGroup.add_member(entity)
                    end
                    validMembers = validMembers + 1
                end
            end
            universe.nonRampantBuilders[group] = nil

            if newGroup then
                local evo = newGroup.force.get_evolution_factor(map.surface)
                local buildCooldown
                if evo < 0.1 then
                    buildCooldown = 3600
                elseif evo < 0.3 then
                    buildCooldown = 40 * 60
                elseif evo < 0.5 then
                    buildCooldown = 30 * 60
                else
                    buildCooldown = 20 * 60
                end
                local squad = createSquad(newGroup.position, map, newGroup, true)
                squad.excluded = true
                squad.onTheWay = true
                squad.nextCommandTick = tick + 36000
                squad.checkTick = tick + 36000	-- some groups get stuck
                squad.status = SQUAD_BUILDING
                local cmd = {type = defines.command.stop, ticks_to_wait = 3600*10, distraction = defines.distraction.none}
                newGroup.set_command(cmd)

                universe.builderSquads[squad] = {builded = 0, buildCooldown = buildCooldown, nextTick = tick}
                universe.groupNumberToSquad[squad.groupNumber] = squad
            end

        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- Paranoidal: settling next to player buildings.
-- Retry with the smaller footprint only near player buildings. Never remove
-- infrastructure to probe a site: failed creation cannot restore a rail network.

local SETTLE_SEARCH_RADIUS = 16
local SCANNER_LAYERS = {"object", "water_tile", "elevated_rail"}
local nearPlayerBuildingsQuery = {position = nil, radius = SETTLE_SEARCH_RADIUS, force = nil,
                                  collision_mask = SCANNER_LAYERS, limit = 1}

local function settleAmongPlayerBuildings(universe, surface, scanner, position)
    local activeForces = universe.activePlayerForces
    if not (activeForces and activeForces[1]) then
        return nil
    end
    nearPlayerBuildingsQuery.position = position
    nearPlayerBuildingsQuery.force = activeForces
    local nearPlayer = surface.count_entities_filtered(nearPlayerBuildingsQuery) > 0
    nearPlayerBuildingsQuery.position = nil
    nearPlayerBuildingsQuery.force = nil
    if not nearPlayer then
        return nil
    end

    return surface.find_non_colliding_position(scanner, position, SETTLE_SEARCH_RADIUS, 1, true)
end

function aiAttackWave.processBuilders(universe, tick)

    local builderSquads = universe.builderSquads
    local processBuild
    local map
    local surface
    local group
    local validMembers
    -- local cnt_squads = 0	-- debug
    for squad, buildData in pairs (builderSquads) do
        -- cnt_squads = cnt_squads + 1	-- debug
        -- if squad and squad.group.valid then
            -- game.print("aiAttackWave.processBuilders: [gps=" .. squad.group.position.x .. "," .. squad.group.position.y .. "," .. squad.group.surface.name .."]")
            -- game.print("group #"..squad.group.unique_id..": "..math.floor((buildData.nextTick - tick)/60).."seconds, builded = ".. buildData.builded)
        -- end
        processBuild = false
        if (not squad) or not (squad.group and squad.group.valid) then
            builderSquads[squad] = nil
        elseif buildData.builded >= 20 then
            builderSquads[squad] = nil
        elseif buildData.nextTick <= tick then
            processBuild = true
        end
        if processBuild then
            map = squad.map
            if (not map) or (not map.surface) or (not map.surface.valid) then
                processBuild = false
            end
        end
        if processBuild and map.hasNonmoddedBiters then
            surface = map.surface
            group = squad.group
            validMembers = 0
            -- champions and Big Monsters enemies are never spent on a nest
            local champions = unitUtils.championUnits(universe)
            for _, entity in pairs(group.members) do
                if entity.valid and (entity.type == "unit") and not (champions and champions[entity.unit_number])
                    and not isForeign(entity.name) then
                    validMembers = validMembers + 1
                    local roll = math.random()
                    local newPosition
                    local entityName
                    if roll < 0.4 then
                        entityName = "medium-worm-turret"
                        newPosition = surface.find_non_colliding_position(
                            "chunk-scanner-turret-rampant",
                            entity.position,
                            16,
                            1,
                            true
                        )
                    else
                        local spawner = entity.commandable.spawner
                        if spawner then
                            local hiveType = universe.buildingHiveTypeLookup[spawner.name]
                            if hiveType then
                                entityName = "biter-spawner"
                            else
                                entityName = spawner.name	-- non-rampant nest
                            end
                        else
                            if (buildData.builded % 2) == 1 then
                                entityName = "spitter-spawner"
                            else
                                entityName = "biter-spawner"
                            end
                        end

                        newPosition = surface.find_non_colliding_position(
                            "chunk-scanner-nest-rampant",
                            entity.position,
                            16,
                            1,
                            true
                        )
                    end
                                            -- game.print("entityName = ".. tostring(entityName).." newPosition is ".. tostring(newPosition and true or false))	-- debug
                    if not newPosition then
                        -- Paranoidal: no room the usual way; settle between player buildings if they are the cause
                        newPosition = settleAmongPlayerBuildings(universe, surface,
                            (roll < 0.4) and "chunk-scanner-turret-small-rampant" or "chunk-scanner-nest-small-rampant",
                            entity.position)
                    end
                    if newPosition then
                        local newEntity = surface.create_entity({name = entityName, position = newPosition, force = entity.force, raise_built = false})
                        if newEntity and newEntity.valid then
                            buildData.builded = buildData.builded + 1
                            buildData.nextTick = tick + (buildData.buildCooldown or 3600)
                            newEntity.spawn_decorations()
                            script.raise_event(defines.events.on_biter_base_built, {entity = newEntity, tick = tick})
                        else
                            buildData.nextTick = tick + 300 -- retry without consuming a build slot
                        end
                        break
                    end
                    entity.destroy()

                end
            end
            if validMembers == 0 then
                builderSquads[squad] = nil
            end
        end
    end
    -- game.print("aiAttackWave.processBuilders, cnt_squads = "..cnt_squads)	-- debug
end
----

aiAttackWaveG = aiAttackWave
return aiAttackWave
