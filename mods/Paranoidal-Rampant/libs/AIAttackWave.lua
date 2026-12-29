if (aiAttackWaveG) then
    return aiAttackWaveG
end
local aiAttackWave = {}

-- imports

local constants = require("Constants")
local mapUtils = require("MapUtils")
local aiPredicates = require("AIPredicates")
local chunkPropertyUtils = require("ChunkPropertyUtils")
local unitGroupUtils = require("UnitGroupUtils")
local task = require("SquadTask")
local movementUtils = require("MovementUtils")
local mathUtils = require("MathUtils")
local config = require("__Paranoidal-Rampant__/config")
local scoreChunks = require("ScoreChunks")
local aiBrain = require("AIBrain")
local field = aiBrain.field
local intel = require('FrontIntel')
local colonyLife = require('ColonyLife')
local strategy = require('FrontStrategy')
local unitUtils = require("UnitUtils")
local squadCompression = require("SquadCompression")
local isForeign = require("ForeignEnemies").isForeign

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
                if (x ~= cX) or (y ~= cY) then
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
    local x, y = origin.x, origin.y
    local squad = createSquad(squadPosition, map, nil, settlers)
    if not squad then return end
    -- Group creation may have run a nested strike. Its source, size and
    -- result must not become the outer request's; recheck the original site.
    origin.x, origin.y = x, y
    if mapUtils.getChunkByXY(map, chunk.x, chunk.y) ~= chunk then
        squad.group.destroy()
        return
    end
    return squad, squadPosition
end

-- Commands up to unitCount nearby units to join the squad; returns the number of units found.
-- source (optional): the nest chunk whose losses decide which units are called first.
local function fillSquad(map, squad, unitCount, source)
    local universe = map.universe
    universe.formGroupCommand.group = squad.group
    -- Scaling vengeance waves can produce a fractional count. The API takes uint32.
    if unitCount < 1 then return 0 end
    universe.formCommand.unit_count = mFloor(unitCount)
    return task.recruit(map, squad, universe.formCommand, source and aiBrain.recruitTaste(map, source))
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
    if map.surface.valid and u.maps[map.surface.index]==map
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
		local settleRoll= 1/(mMax(9-FreeNeighborChunks, 1)) -- 8 = 1, 7 = 1/2, 6 = 1/3, 5 = 1/4 ...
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
						squad.kamikaze = mRandom() < map.kamikazeThreshold
                        if not keepSlot(map,squad,chunk,AI_SETTLER_COST) then return false end
                        if not task.register(map, squad) then dropSquad(squad); return false end
						universe.builderCount = universe.builderCount + 1
						local rangeKf = 1
						if map.state == AI_STATE_MIGRATING then
							rangeKf =  0.7 + mMin(chunk[BASE_DETECTION_PHEROMONE]/map.no_pollution_attack_threshold, 0.3)
						end
						local settlerCost = math.floor(AI_SETTLER_COST * rangeKf)
						map.points = map.points - settlerCost
                        if universe.colonyOrders then
                            colonyLife.provision(map,chunk,squad,game.tick)
                            if not squad.siege then squad.frontier = aiBrain.operations.frontier(map,chunk,game.tick) end
                        end
						printSpending(map, settlerCost, settlerType, squadPosition)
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
				squad.kamikaze = false
                if not keepSlot(map,squad,chunk,settlerCost) then return false end
                if not task.register(map, squad) then dropSquad(squad); return false end
				universe.builderCount = universe.builderCount + 1

				map.points = map.points - settlerCost
				printSpending(map, settlerCost, "claiming resource", squadPosition)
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
    -- The call of a champion (libs/ChampionHunt.lua): the first nests that can
    -- pay send their squads to it. A fair duel keeps all other revenge away.
    local call = map.championCall
    if call and (game.tick >= call.untilTick or call.left <= 0) then map.championCall,call = nil,nil end
    if call and not call.nests[chunk] then call = nil end
    if not call and (map.duelTruce or 0) > game.tick then return false end
    -- Revenge must not spend the points kept for the awaited second arm.
    if map.campaign and aiBrain.active(universe) and map.points < finalSquadCost+finalVengenceSquadCost
        and aiBrain.operations.holding(map,game.tick,true) then return false end
    if (universe.squadCount < universe.AI_MAX_SQUAD_COUNT) and
        ((map.points - finalVengenceSquadCost) > 0) and
        (call or mRandom() < map.formSquadThreshold)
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

                local foundUnits = fillSquad(map, squad, mMin(attackWaveScaling(map), getAttackWaveMaxSize(universe)*0.8), chunk)
                if (foundUnits > 0) then
                    squad.kamikaze = mRandom() < map.kamikazeThreshold
                    if not keepSlot(map,squad,chunk,finalVengenceSquadCost,universe.AI_MAX_SQUAD_COUNT,aiPredicates.canHunt) then return false end
                    if not task.register(map, squad) then dropSquad(squad); return end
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
                        squad.retreatAt = 0.6 -- adjusted by aiBrain.temper once gathered
                        -- After a retreat the squad looks for another side as seen from its nest.
                        squad.originX,squad.originY = chunk.x+16,chunk.y+16
                        -- They also report what they see, without joining operations.
                        squad.doctrineEpoch,squad.orderEpoch = universe.doctrineEpoch,map.orderEpoch
                        if call then
                            call.left = call.left-1
                            squad.goal = {kind="approach",x=call.x,y=call.y,reach=24,untilTick=game.tick+7200}
                        end
                        if universe.colonyOrders then intel.assign(map,squad,chunk,game.tick,false) end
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
local function addSpiders(map, squad, unitCount, foundUnits)
    local placesLeft = unitCount - foundUnits
    if placesLeft >= spiderUnitWeight and squad.group.valid then
		local foundSpiders = map.surface.find_entities_filtered({
			force  = squad.group.force,
			position = map.universe.position,
			radius = 64,
			type = "spider-unit"
			})
        for _, spiderUnit in pairs(foundSpiders) do
            local cmd = spiderUnit.valid and spiderUnit.commandable
            if cmd and not cmd.parent_group and not isForeign(spiderUnit.name) then
                squad.group.add_member(spiderUnit)
                if cmd.valid and cmd.parent_group == squad.group then
                    squad.hasSpiders = true
                    foundUnits = foundUnits + 1
                    placesLeft = placesLeft - spiderUnitWeight
                    if placesLeft < spiderUnitWeight then break end
                end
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
    -- A colony patrol can also report independently along the ordinary
    -- scent line. Without a real seat a second scout needs its own route.
    local patrol = tactic=='probe' and firstSquad.watch and aiBrain.life.source(map,chunk)
    if patrol then patrol.patrolAfter=tick+3600 end
    local recon = patrol and strategy.inquiry(map,colonyLife.board(map),patrol,tick)
    local shore = patrol and not recon and not firstSquad.goal and intel.shoreReport(map,firstSquad,tick)
    if stage1 and stage1.count>1 and (tactic~='probe' or firstSquad.goal or patrol) then
		for i = 2, stage1.count do
			local cost = mFloor(finalSquadCost * stage1.costK)
			if (universe.squadCount >= universe.AI_MAX_SQUAD_COUNT) or ((map.points - cost) < 0) then
				break
			end
            local survey
            if tactic=='probe' then
                local point,sector=aiBrain.pickApproach(map,chunk,'explore',nil,firstSquad.goalSector)
                if not point and not patrol then break end
                survey={waypoint=point,sector=sector,patrol=not point}
            end
			local squad, squadPosition = placeSquad(map, chunk, squadDirection)
            if not squad or not keepSlot(map,squad,nil,cost,universe.AI_MAX_SQUAD_COUNT) then break end
			local foundUnits = fillSquad(map, squad, unitCount, chunk)
			if foundUnits <= 0 then
				dropSquad(squad)
				break
			end
			squad.kamikaze = mRandom() < map.kamikazeThreshold
            if not keepSlot(map,squad,nil,cost,universe.AI_MAX_SQUAD_COUNT) then break end
            if not task.accept(map, squad, cost, true) then
                dropSquad(squad)
                break
            end
			squad.startSize = foundUnits
            if universe.colonyMind then squad.formationCost = cost end
            local actual, doctrine = aiBrain.fitTactic(tactic,stage1,foundUnits)
            aiBrain.prepareSquad(map,squad,chunk,actual,doctrine,actual=='probe' and survey or nil,tick)
            if universe.colonyOrders then intel.assign(map,squad,chunk,tick,false) end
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
    if spec.followUp and (recon or shore or (firstSquad.goal and firstSquad.goal.kind == "approach")) then
        local plan = {approach=spec.approach,refSector=firstSquad.goalSector}
        if tactic == "feint" then
            plan.source, plan.x, plan.y = firstSquad.groupNumber, firstSquad.goal.x, firstSquad.goal.y
        end
        local queued=aiBrain.scheduleFollowUp(map,chunk,tactic,tick,plan)
        if tactic == "feint" then firstSquad.feintPlan=queued
        elseif tactic == 'probe' and queued then
            if universe.colonyOrders then intel.probes(map,squads,queued,tick,shore) end
            if not queued.board then aiBrain.trackProbes(queued,squads) end
        end
	end
end

-- A scouting party or diversion is not a main assault. Don't accelerate a
-- flight towards the opposite side before a real follow-up is admitted.
local function callFlights(map,chunk,squad,tick)
    local ai=aiBrain.getMapAI(map)
    ai.escortUntil=tick+5400
    ai.escortX=(squad.goal and squad.goal.x) or (chunk.x+16)
    ai.escortY=(squad.goal and squad.goal.y) or (chunk.y+16)
	if (ai.nextFlightTick > tick + 600) and ((tick - (ai.lastFlightTick or 0)) > 1800) then
		ai.nextFlightTick = tick + 600
	end
end

local function patrolSlot(map,chunk,tick)
    return aiBrain.patrolSlot(map,chunk,tick,config.getAttackWaveSize(map))
end

-- plan (optional): delayed main strike of a two-stage tactic, from aiBrain.popDueFollowUp
-- remoteInterfaceParameters.external: an attack ordered by another mod (formStrikeSquads): any nest chunk, no
-- cooldown, no cost and no effect on the attack schedule of the AI; the number of units is returned in .units
function aiAttackWave.formSquads(map, chunk, tick, remoteInterfaceParameters, plan, pool)
    if not aiPredicates.attackAllowed(map, tick) then return false end
    -- the awaited second arm of an operation respects the lull after a duel as well
    if not remoteInterfaceParameters and aiPredicates.resting(map, tick) then return false end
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
        -- The original source has already passed the normal attack roll.
        -- One alternative from the same active queue, one recruitment only;
        -- cooldown and any failed-recruitment rescan belong to the real source.
        local priority,need,wing
        -- During the pause between waves only the awaited second arm may form.
        local paused = ordinary and (map.state==AI_STATE_AGGRESSIVE or map.state==AI_STATE_GROWING)
            and (map.canAttackTick or 0)>=tick
        if ordinary and pool and universe.colonyOrders and map.campaign and pool~=map.chunkToNests then
            local seat,scout,size,arm=aiBrain.operations.prioritySource(map,chunk,pool,tick,field.held,patrolSlot,paused)
            -- An inquiry still goes through chooseTactic and the normal
            -- probe prices, roster limits, gathering and return journey.
            if seat and attackWaveValidCandidate(seat,map) then chunk,priority,need,wing=seat,not scout,size,arm end
        end
        if paused and not priority then return false end
        if ordinary and not priority and map.campaign and map.points<2*finalSquadCost
            and aiBrain.operations.holding(map,tick) then return false end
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
				local tactic, weak, survey
				local spec
                local breach = ordinary and field.breachFor(map, chunk, tick)
				if not remoteInterfaceParameters then
                    if breach or priority then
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
                            -- Pick once, before pricing a detachment. Colony scouts
                            -- can also take a delivered shore hint after admission.
                            if tactic=='feint' or (tactic=='probe' and not (universe.colonyOrders and aiBrain.life.source(map,chunk))) then
                                local point,sector=aiBrain.pickApproach(map,chunk,spec.approach)
                                if point then survey={waypoint=point,sector=sector}
                                else tactic,spec='assault',TACTICS.assault end
                            end
						end
					end
				end
				if universe.undergroundAttack and not breach and not wing and (not remoteInterfaceParameters) and aiBrain.heavyScriptsAllowed(universe)
					and ((not tactic) or (tactic == "assault"))
					and (map.undergroundAttackProbability > 0) and (mRandom() < map.undergroundAttackProbability)  then
					squad.undergoundAttack = "common"
				end
                squad.rabid = mRandom() < 0.03 and not wing -- the operation does not admit such an arm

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
                -- Recruit for the wall we were called to, within the usual wave
                -- limit and at a proportional price. Suppression still applies.
                if priority and need and need>scaledWaveSize and need<=map.attackWaveUpperBound
                    and not (map.supressionData and (map.supressionData.supressionEndTick or 0)>=tick) then
                    local price = mFloor(finalSquadCost*mMax(1,need/config.getAttackWaveSize(map)))
                    if map.points>=price then scaledWaveSize,squadCost = mCeil(need),price end
                end
				local unitCount = scaledWaveSize
				if remoteInterfaceParameters and remoteInterfaceParameters.size and remoteInterfaceParameters.size > 0 then
					unitCount = remoteInterfaceParameters.size
				end

                local foundUnits = fillSquad(map, squad, unitCount, not remoteInterfaceParameters and chunk)
				foundUnits = addSpiders(map, squad, unitCount, foundUnits)
				-- an ordered attack does not send a few units on a long march: below minUnits the squad is dropped
				local minUnits = (external and remoteInterfaceParameters.minUnits) or 1
                -- During the pause only an arm the operation can admit may leave: a
                -- smaller one would be an ordinary attack. Nothing is paid for it.
                if paused and wing then minUnits = mMax(6,need) end
                if (foundUnits >= minUnits) then
                    squad.kamikaze = mRandom() < map.kamikazeThreshold and not wing

                    if not keepSlot(map,squad,source,not external and squadCost,limit) then return false end
                    if not task.accept(map, squad, not external and squadCost or nil) then
                        dropSquad(squad)
                        return false
                    end
                    squadCreated = true
					if external then
						remoteInterfaceParameters.squad = squad
						remoteInterfaceParameters.units = foundUnits
						return true
					end

                    -- Publish before a second arm can notify another listener.
                    -- A follow-up may bypass a cooldown, not shorten it.
                    chunk.nextSquadTick = mMax(chunk.nextSquadTick or 0,tick+1800)
					if tactic then
                        squad.startSize = foundUnits
                        if universe.colonyMind then squad.formationCost=squadCost end
                        -- the operation admits or refuses it once it has gathered
                        if wing and foundUnits>=need then
                            aiBrain.operations.invited(map,wing,squad,squadCost,paused,tick)
                        end
                        local actual, doctrine, short = aiBrain.fitTactic(tactic,spec,foundUnits,plan)
                        local missionPlan = plan or survey
                        if short then missionPlan=nil end
                        aiBrain.prepareSquad(map,squad,chunk,actual,doctrine,missionPlan,tick,weak)
                        if ordinary and universe.colonySurface then
                            aiBrain.colony.orders.nominate(map,squad,tick,tactic=="assault" and not breach and not wing and not squad.undergoundAttack)
                        end
                        if breach then field.useBreach(map, squad, breach, tick) end
                        if universe.colonyOrders then
                            intel.assign(map,squad,chunk,tick,false)
                            if squad.watch and ordinary and not breach and not short and not squad.colonySlot then
                                squad.watch.free=true
                            end
                            if missionPlan and missionPlan.receipt and squad.goal then
                                intel.receipt(map,squad,missionPlan.receipt,missionPlan.board)
                            end
                        end
						aiBrain.describeSquad(map, squad, plan and "follow-up" or nil, foundUnits, squadPosition)
						if not plan then
							formTacticExtras(map, chunk, tick, actual, squad, squadDirection, scaledWaveSize, finalSquadCost, weak)
						end
                        if not squad.support and not short then callFlights(map,chunk,squad,tick) end
					end
					
                    if tick and (not plan) and (not paused) and ((map.state == AI_STATE_AGGRESSIVE) or (map.state ==AI_STATE_GROWING)) then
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
    if pool then return squadCreated,chunk end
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
    -- A listener of on_unit_group_created can synchronously order another strike.
    local parameters = {ignoreSquadLimit = true, external = true, minUnits = STRIKE_MIN_UNITS}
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
local function builderMap(universe, members, surface)
    local index = surface.index
    local map = universe.maps[index]
    if not map or map.surface ~= surface or (members.surfaceIndex and members.surfaceIndex ~= index) then return end
    -- Old arrivals have no tag, even on maps that already had a generation.
    -- Zero distinguishes an arrival on a legacy map from an untagged one.
    local generation = map.baseGeneration or 0
    if members.mapGeneration == nil and not map.requireBuilderGeneration then
        members.mapGeneration = generation
    end
    if members.mapGeneration ~= generation then return end
    if not members.surfaceIndex then members.surfaceIndex = index end
    return map
end

function aiAttackWave.processNonRampantBuilders(universe, tick)
	for group, members in pairs (universe.nonRampantBuilders) do
        if group.valid then
            if not builderMap(universe, members, group.surface) then
                universe.nonRampantBuilders[group] = nil
            end
        else
            local map, newGroup
            local champions = unitUtils.championUnits(universe)
            for i = 1, #members do
                local entity = members[i]
                local cmd = entity.valid and entity.type == "unit" and entity.commandable
                if cmd and not cmd.parent_group and entity.force.name == "enemy" and not isForeign(entity.name)
                        and not (champions and champions[entity.unit_number]) then
                    if not newGroup and (not members.surfaceIndex or members.surfaceIndex == entity.surface.index) then
                        map = builderMap(universe, members, entity.surface)
                        if not map then break end
                        newGroup = task.create(map, entity.position, entity.force)
                        if not newGroup then break end
                    end
                    if newGroup then task.transfer(universe, entity, nil, newGroup) end
                end
            end
            if newGroup and not newGroup.valid then newGroup = nil end
            if newGroup and #newGroup.members == 0 then newGroup.destroy(); newGroup = nil end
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
                squad.excluded, squad.status = true, SQUAD_BUILDING
                squad.nextCommandTick, squad.checkTick = tick + 36000, tick + 36000
                local cmd = {type = defines.command.stop, ticks_to_wait = 36000, distraction = defines.distraction.none}
                if not task.register(map, squad) then
                    dropSquad(squad)
                elseif task.issue(map, squad, newGroup, cmd) then
                    squad.builderMission = {builded = 0, buildCooldown = buildCooldown, nextTick = tick}
                    universe.builderSquads[squad] = squad.builderMission
                    squadCompression.squadDecompress(universe, map.surface, squad, newGroup, nil, true)
                end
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

local function buildSite(universe, surface, entity, count)
    local worm = math.random() < 0.4
    local name = worm and "medium-worm-turret" or "biter-spawner"
    if not worm then
        local source = entity.commandable.spawner
        if source and source.valid and not isForeign(source.name) then
            if not universe.buildingHiveTypeLookup[source.name] then name = source.name end
        elseif count % 2 == 1 then
            name = "spitter-spawner"
        end
    end
    local scanner = worm and "chunk-scanner-turret-rampant" or "chunk-scanner-nest-rampant"
    local position = surface.find_non_colliding_position(scanner, entity.position, SETTLE_SEARCH_RADIUS, 1, true)
    if not position then
        scanner = worm and "chunk-scanner-turret-small-rampant" or "chunk-scanner-nest-small-rampant"
        position = settleAmongPlayerBuildings(universe, surface, scanner, entity.position)
    end
    if not position or surface.can_place_entity{name = name, position = position, force = entity.force} then
        return name, position
    end
    -- Scanners ignore units and can select the builder's own tile. Search once
    -- with the actual structure, keeping the original radius and clearance.
    position = surface.find_non_colliding_position(name, entity.position, SETTLE_SEARCH_RADIUS, 1, true)
    if position and surface.can_place_entity{name = scanner, position = position, force = entity.force}
            and surface.can_place_entity{name = name, position = position, force = entity.force} then
        return name, position
    end
    return name, nil
end

function aiAttackWave.processBuilders(universe, tick)
    local builderSquads = universe.builderSquads
    for squad, buildData in pairs(builderSquads) do
        local processBuild = false
        local map = squad.map
        if not map or not task.owns(map, squad, squad.group) then
            builderSquads[squad] = nil
        else
            squad.builderMission = buildData
            if buildData.builded >= 20 then
                builderSquads[squad] = nil
            elseif buildData.nextTick <= tick then
                processBuild = true
                buildData.nextTick = tick + 300
            end
        end
		if processBuild and map.hasNonmoddedBiters then
            local surface, group = map.surface, squad.group
            local validMembers, attempts = 0, 0
            local champions = unitUtils.championUnits(universe)
            local members = group.members
            local first = buildData.cursor or 1
            for offset = 0, #members - 1 do
                local index = (first + offset - 1) % #members + 1
                local entity = members[index]
				if entity.valid and (entity.type == "unit") and not (champions and champions[entity.unit_number])
                    and entity.force.name == "enemy" and not isForeign(entity.name) and entity.commandable
                    and entity.commandable.parent_group == group then
                    validMembers = validMembers + 1
                    if universe.compressedUnits[entity.unit_number] then
                        squadCompression.decompressUnit(universe, surface, entity)
                    elseif not unitUtils.replacementBlocked(universe, entity) and entity.can_be_destroyed() then
                        -- Bound failed placement searches and resume with the next builder.
                        attempts = attempts + 1
                        buildData.cursor = index + 1
                        local entityName, newPosition = buildSite(universe, surface, entity, buildData.builded)
                        if newPosition then
                            -- No raised events until both steps commit. A failed spend
                            -- rolls back only the provisional enemy structure.
                            local newEntity = surface.create_entity{name = entityName, position = newPosition,
                                force = entity.force, quality = entity.quality, raise_built = false}
                            if newEntity and newEntity.valid then
                                if entity.destroy() then
                                    buildData.builded = buildData.builded + 1
                                    buildData.nextTick = tick + (buildData.buildCooldown or 3600)
                                    newEntity.spawn_decorations()
                                    script.raise_event(defines.events.on_biter_base_built, {entity = newEntity, tick = tick})
                                else
                                    unitUtils.rollbackReplacement(universe, entity, newEntity)
                                end
                            end
                            break
                        end
                        if attempts >= 4 then break end
                    end
					
				end
			end
			if validMembers == 0 then
				builderSquads[squad] = nil	
			end
		end
	end
end
---- 

aiAttackWaveG = aiAttackWave
return aiAttackWave
