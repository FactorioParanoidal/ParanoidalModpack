if (squadAttackG) then
    return squadAttackG
end
local squadAttack = {}
local task = require("SquadTask")
squadAttack.task = task

-- imports

local constants = require("Constants")
local customAlerts = require("CustomAlerts")
local mapUtils = require("MapUtils")
local chunkQueue = require("ChunkQueue")
local movementUtils = require("MovementUtils")
local mathUtils = require("MathUtils")
local chunkPropertyUtils = require("ChunkPropertyUtils")
local scoreChunks = require("ScoreChunks")
local squadCompression = require("SquadCompression")
local aiBrain = require("AIBrain")
local field = aiBrain.field
local intel = require('FrontIntel')
local operations = require('FrontOperations')
local colonyOutcome = require("ColonyOutcome")
local attackAllowed = require("AIPredicates").attackAllowed
local unitUtils = require("UnitUtils")
local foreignEnemies = require("ForeignEnemies")


-- constants

local PLAYER_PHEROMONE = constants.PLAYER_PHEROMONE
local BASE_PHEROMONE = constants.BASE_PHEROMONE
local BASE_DETECTION_PHEROMONE = constants.BASE_DETECTION_PHEROMONE
local PLAYER_PHEROMONE_GENERATOR_AMOUNT = constants.PLAYER_PHEROMONE_GENERATOR_AMOUNT
local MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK = constants.MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK


local FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT = constants.FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT
local SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT = constants.SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT


local SQUAD_BUILDING = constants.SQUAD_BUILDING

local SQUAD_RAIDING = constants.SQUAD_RAIDING
local SQUAD_SETTLING = constants.SQUAD_SETTLING
local SQUAD_GUARDING = constants.SQUAD_GUARDING
local SQUAD_RETREATING = constants.SQUAD_RETREATING


local PLAYER_PHEROMONE_MULTIPLER = constants.PLAYER_PHEROMONE_MULTIPLER

local DEFINES_DISTRACTION_NONE = defines.distraction.none
local DEFINES_DISTRACTION_BY_ENEMY = defines.distraction.by_enemy
local DEFINES_DISTRACTION_BY_ANYTHING = defines.distraction.by_anything
local DEFINES_DISTRACTION_BY_DAMAGE = defines.distraction.by_damage	-- + !КДА 

-- imported functions
local isSquadDetected = customAlerts.isSquadDetected

local euclideanDistancePoints = mathUtils.euclideanDistancePoints

local findMovementPosition = movementUtils.findMovementPosition

local removeSquadFromChunk = chunkPropertyUtils.removeSquadFromChunk
local addDeathGenerator = chunkPropertyUtils.addDeathGenerator
local getDeathGenerator = chunkPropertyUtils.getDeathGenerator

local getNestCount = chunkPropertyUtils.getNestCount

local getNeighborChunks = mapUtils.getNeighborChunks
local addSquadToChunk = chunkPropertyUtils.addSquadToChunk
local getChunkByXY = mapUtils.getChunkByXY
local positionToChunkXY = mapUtils.positionToChunkXY
local addMovementPenalty = movementUtils.addMovementPenalty
local positionFromDirectionAndFlat = mapUtils.positionFromDirectionAndFlat


local euclideanDistanceNamed = mathUtils.euclideanDistanceNamed


local getPlayerBaseGenerator = chunkPropertyUtils.getPlayerBaseGenerator
local getResourceGenerator = chunkPropertyUtils.getResourceGenerator

local scoreNeighborsForAttack = movementUtils.scoreNeighborsForAttack
local scoreNeighborsForSettling = movementUtils.scoreNeighborsForSettling
local scoreNeighborsForRetreat = movementUtils.scoreNeighborsForRetreat
local getSquadsOnChunk = chunkPropertyUtils.getSquadsOnChunk
local getPlayerTurretCount = chunkPropertyUtils.getPlayerTurretCount

local scoreResourceLocationKamikaze = scoreChunks.scoreResourceLocationKamikaze
local scoreSiegeLocation = scoreChunks.scoreSiegeLocation
local scoreSiegeLocationKamikaze = scoreChunks.scoreSiegeLocationKamikaze
local scoreResourceLocation = scoreChunks.scoreResourceLocation
local scoreAttackLocation = scoreChunks.scoreAttackLocation
local scoreAttackKamikazeLocation = scoreChunks.scoreAttackKamikazeLocation

local validSiegeLocation = scoreChunks.validSiegeLocation
local validSettlerLocation = scoreChunks.validSettlerLocation

local processCompression = squadCompression.processCompression
local clearComresseData = squadCompression.clearComresseData
local championUnits = unitUtils.championUnits
local isForeign = foreignEnemies.isForeign

local mSqrt = math.sqrt
local mRandom = math.random

------------------squadCompression---------------------------------------

---------------------------------------------------------------------------

local function settleHere(map, group, squad, dontDistract)
	if not squad then
		return
	end	
    local universe = map.universe
    local surface = map.surface
	--------- purple cloud
    local targetPosition = universe.position
    targetPosition.x = group.position.x
    targetPosition.y = group.position.y

    if universe.aiPointsPrintSpendingToChat then
        game.print("Обосновались: [gps=" .. targetPosition.x .. "," .. targetPosition.y .. "," .. group.surface.name .."]")
    end
    group.surface.create_entity(universe.createBuildCloudQuery)	
	---------

	local cmd = {type = defines.command.stop, ticks_to_wait = 3600*10}
	if squad.kamikaze or dontDistract then
		cmd.distraction = DEFINES_DISTRACTION_NONE
	else
		cmd.distraction = DEFINES_DISTRACTION_BY_ENEMY
	end
	squad.status = SQUAD_BUILDING

	if squad.compressed then
		squadCompression.squadDecompress(universe, surface, squad, group)
	end	
	
	-- AI bug. if some non-default units ignore build_base command. Also, this destroy group after some failed commands
	-- also, group cam cancel building after 1st builded nest. so, lets build by replacing unit by nest/worm
    -- A repeated stop command is not another building mission. Adopt saved
    -- counters and cooldowns, including those of engine-created settlers.
    local mission = squad.builderMission or universe.builderSquads[squad] or {builded = 0, nextTick = game.tick + 300}
    squad.builderMission = mission
    if mission.builded < 20 then universe.builderSquads[squad] = mission end
	
    if not task.issue(map, squad, group, cmd) then return end
    squad.nextCommandTick, squad.checkTick = game.tick + 36000, game.tick + 36000
	
	if not squad.excluded then
		if squad.settlers then
			universe.builderCount = universe.builderCount - 1
		else
			universe.squadCount = universe.squadCount - 1
		end
		squad.excluded = true
	end	

	
end

local function goToLastvalidSettlerLocation(universe, group, squad)
	local map, site, seen = squad.map, squad.lastValidChunk, squad.lastValidPosition
	-- Where the squad itself stood, else the middle of the chunk. The corner of a
	-- valid chunk can lie in water or belong to the next chunk.
	local position = seen and findMovementPosition(map.surface, seen)
	if not position or mapUtils.getChunkByPosition(map, position) ~= site then
		position = findMovementPosition(map.surface, {x = site.x + 16, y = site.y + 16}) or position
	end
	squad.lastValidPosition = nil
	if not position then
		squad.lastValidChunk = nil
		settleHere(map, group, squad, true)
		return
	end
	local cmd = universe.compoundMoveCommand
	cmd.commands[2].destination.x = position.x
	cmd.commands[2].destination.y = position.y
	-- the template is shared: do not inherit the distraction of another squad
	cmd.commands[2].distraction = squad.kamikaze and DEFINES_DISTRACTION_NONE or DEFINES_DISTRACTION_BY_DAMAGE
    if not task.issue(squad.map, squad, group, cmd) then return end

	squad.settleFirstChance	= true
	--game.print("settle ("..groupPosition.x..","..groupPosition.y..") - maxDistance, last valid chunk ("..squad.lastValidChunk.x..","..squad.lastValidChunk.y..")")			
	squad.lastValidChunk = nil
	squad.nextCommandTick = game.tick + 120	
 	squad.checkTick = game.tick + 18000 	
end

local function settleMove(map, squad)
	if not squad then
		return
	end	

    local universe = map.universe
    local targetPosition = universe.position
    local targetPosition2 = universe.position2
    local group = squad.group

    local groupPosition = group.position
    local x, y = positionToChunkXY(groupPosition)
    local chunk = getChunkByXY(map, x, y)
    local scoreFunction = scoreResourceLocation
 	local validFunction = validSettlerLocation
    if squad.siege then
		validFunction = validSiegeLocation
        if squad.kamikaze then
            scoreFunction = scoreSiegeLocationKamikaze
        else
            scoreFunction = scoreSiegeLocation
        end
    elseif squad.kamikaze then
        scoreFunction = scoreResourceLocationKamikaze
    end
	
    -- A party sent by a campaign walks towards the front, not towards ore.
    local front = squad.frontier
    if front then
        scoreFunction = function(m, c)
            local dx, dy = c.x + 16 - front.x, c.y + 16 - front.y
            return scoreResourceLocation(m, c) - c[constants.RESOURCE_PHEROMONE] - 8 * mSqrt(dx * dx + dy * dy)
        end
    end

    -- The group may finish on unregistered ground. Keep the paid mission
    -- and its real position, but never borrow a replacement at the old x/y.
    if not chunkQueue.isLive(map, squad.prevChunk) then squad.prevChunk = -1 end
    if squad.lastValidChunk and not chunkQueue.isLive(map, squad.lastValidChunk) then
        squad.lastValidChunk = nil
    end
    if chunk == -1 then chunk = squad.prevChunk end
    if chunk ~= -1 then
        addDeathGenerator(map, chunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)
        addSquadToChunk(map, chunk, squad)
    end
    if chunk ~= squad.prevChunk then
		if validFunction(map, chunk) then
			squad.lastValidChunk = chunk
			squad.lastValidPosition = {x = groupPosition.x, y = groupPosition.y}
		end	
		addMovementPenalty(squad, chunk)
	end
    local distance = euclideanDistancePoints(groupPosition.x,
                                             groupPosition.y,
                                             squad.originPosition.x,
                                             squad.originPosition.y)
    local cmd
    local position
    local surface = map.surface

    if squad.settleFirstChance and squad.lastValidChunk == chunk then
		settleHere(map, group, squad, true)
	elseif distance >= squad.maxDistance then
		if getNestCount(map, chunk) == 0 then
			settleHere(map, group, squad)
		elseif squad.lastValidChunk then
			goToLastvalidSettlerLocation(universe, group, squad)
		else
			squad.settleFirstChance	= true						--------------------------------------------------------------
			squad.maxDistance = squad.maxDistance + 1
		end
	elseif front and (chunk ~= -1) and (getNestCount(map, chunk) == 0) and validFunction(map, chunk)
        and ((groupPosition.x - front.x)^2 + (groupPosition.y - front.y)^2 <= 176^2) then
		settleHere(map, group, squad)
	elseif (not front) and (getResourceGenerator(map, chunk) ~= 0) and (getNestCount(map, chunk) == 0) then
		settleHere(map, group, squad)
    else
        local attackChunk,
            attackDirection,
            nextAttackChunk,
            nextAttackDirection = scoreNeighborsForSettling(map,
                                                            chunk,
                                                            getNeighborChunks(map, x, y),
                                                            scoreFunction)
		local prevChunk 
		if not (squad.prevChunk and (squad.prevChunk ~= -1)) then
			prevChunk = {x = 1, y = 1}	-- we never find chunk(x=1, y=1) becouse coordinates are multiples of 32
		else
			prevChunk = squad.prevChunk
		end
		if (attackDirection ~= 0) and (prevChunk.x == attackChunk.x) and (prevChunk.y == attackChunk.y) then
			if (getNestCount(map, chunk) == 0) then
				settleHere(map, group, squad, true)
			elseif squad.lastValidChunk then
				goToLastvalidSettlerLocation(universe, group, squad)
			else
				settleHere(map, group, squad, true)
			end
		else
            -- An outpost stops short of the player's buildings instead of attacking.
			if (attackChunk == -1) or (front and ((getPlayerBaseGenerator(map, attackChunk) ~= 0)
                or ((nextAttackChunk ~= -1) and (getPlayerBaseGenerator(map, nextAttackChunk) ~= 0)))) then
				settleHere(map, group, squad, true)
			elseif (attackDirection ~= 0) then
				local attackPlayerThreshold = universe.attackPlayerThreshold

				positionFromDirectionAndFlat(attackDirection, groupPosition, targetPosition)
				if (nextAttackChunk ~= -1) then
					positionFromDirectionAndFlat(nextAttackDirection, targetPosition, targetPosition2)
					position = findMovementPosition(surface, targetPosition2)
					if position then
						attackChunk = nextAttackChunk
					else
						nextAttackChunk = -1	-- no landing two chunks ahead: one chunk only
					end
				end
				position = position or findMovementPosition(surface, targetPosition)
				if not position then
					-- nowhere to go, as with no route at all
					settleHere(map, group, squad, true)
					squad.prevChunk = chunk
					return
				end

				if position then
					targetPosition.x = position.x
					targetPosition.y = position.y
					if nextAttackChunk ~= -1 then
						addDeathGenerator(map, nextAttackChunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)			-- FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT
					else
						addDeathGenerator(map, attackChunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)			-- FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT
					end
				end

				if (getPlayerBaseGenerator(map, attackChunk) ~= 0) or
					(attackChunk[PLAYER_PHEROMONE] >= attackPlayerThreshold)
				then
					cmd = universe.compoundAttackCommand

					if not squad.rabid then
						squad.frenzy = true
						squad.frenzyPosition.x = groupPosition.x
						squad.frenzyPosition.y = groupPosition.y
					end
				else
					cmd = universe.compoundMoveCommand
					if squad.rabid or squad.kamikaze then
						cmd.commands[2].distraction = DEFINES_DISTRACTION_NONE
					else
						cmd.commands[2].distraction = DEFINES_DISTRACTION_BY_DAMAGE	-- DEFINES_DISTRACTION_BY_ENEMY
					end
				end
                if not task.issue(map, squad, group, cmd) then return end
                squad.checkTick = game.tick + 18000
			else
				settleHere(map, group, squad, true)
			end
		end	
		squad.prevChunk = chunk	-- prevent 1-2-1-2-1-2-1.. moving
    end
end

-- Speed stickers last 600 ticks. They were created for every member on every move step of the squad (every 1-3
-- seconds), now at most once per SPEED_BUFF_REFRESH ticks. Members that join later get it on the next refresh.
-- Champions keep the speed they were given (libs/Champions.lua); Big Monsters enemies get no stickers either.
local SPEED_BUFF_REFRESH = 540
local speedStickerQuery = {name = nil, force = nil, position = nil, target = nil}
local function applySpeedBuffToGroup(map, squad, group)
	if (not group) or (not group.valid) then
		return
	end	
	local tick = game.tick
	if squad.speedBuffUntil and (squad.speedBuffUntil > tick) then
		return
	end
	squad.speedBuffUntil = tick + SPEED_BUFF_REFRESH
	local surface = map.surface
	local champions = championUnits(map.universe)
	local query = speedStickerQuery
	query.force = group.force
	for _, entity in pairs(group.members) do
		if entity.valid and (entity.type == "unit") and not (champions and champions[entity.unit_number])
			and not isForeign(entity.name) then
			-- 3x below 0.8 tiles per tick, which is every unit in practice
			query.name = (entity.speed < 0.8) and "3xSpeed-sticker-rampantFixed" or "2xSpeed-sticker-rampantFixed"
			query.position = entity.position
			query.target = entity
			surface.create_entity(query)
		end
	end
	query.target = nil
	query.force = nil
end

-- create non-rampant group and set command to create base. Original group has at least 1 member after this
local function partiallySettleHere(map, group, squad, numSettlers)
	if not squad then
		return
	end	
	if not map.hasNonmoddedBiters then
		return
	end
    local surface, universe = map.surface, map.universe
    if squad.compressed then
        squadCompression.squadDecompress(universe, surface, squad, group)
    end
    local members = group.members
    if #members == 0 then return end

    local newGroup = task.create(map, group.position, group.force)
    if not newGroup then return end
    if not task.owns(map, squad, group) then
        if #newGroup.members == 0 then newGroup.destroy() end
        return
    end
	local evo = group.force.get_evolution_factor(surface)
	local newEntityName
	if evo >= 0.9 then
		newEntityName = "behemoth-spitter"
	elseif evo >= 0.6 then
		newEntityName = "big-spitter"
	elseif evo >= 0.3 then
		newEntityName = "medium-spitter"
	else
		newEntityName = "small-spitter"
	end
	
    local targetPosition = universe.position
	targetPosition.x = group.position.x
	targetPosition.y = group.position.y
	-- The new group is initially empty. Use the same candidate snapshot; validate each transfer.
	local membersTotal = #members + squadCompression.countPackedUnits(universe, members)
	if numSettlers >= membersTotal then
		numSettlers = membersTotal - 1
	end
	local champions = championUnits(universe)
	for _, entity in pairs(members) do
		if numSettlers <= 0 then
			break
		end
		-- champions and Big Monsters enemies are not turned into settlers
		while (numSettlers > 0) and entity.valid and (entity.type == "unit")
            and not unitUtils.replacementBlocked(universe, entity)
            and entity.commandable and entity.commandable.parent_group == group
			and not (champions and champions[entity.unit_number]) and not isForeign(entity.name) do
			 local newEntity = surface.create_entity({
				name = newEntityName,
				quality = entity.quality,
				direction = entity.direction,
				position = entity.position, 
				force = entity.force,
				})
			if not (newEntity and newEntity.valid) then
				break
			end
            newGroup.add_member(newEntity)
            local position = entity.position
            if not (newEntity.commandable and newEntity.commandable.parent_group == newGroup)
                    or not (squadCompression.takeUnitFromPack(universe, entity) or entity.destroy()) then
                unitUtils.rollbackReplacement(universe, entity, newEntity)
                break
            end
            surface.create_trivial_smoke({name = "digIn-dust-nonTriggerCloud-rampant", position = position})
            numSettlers = numSettlers - 1
		end
	end
	
    if newGroup.valid then
        if #newGroup.members > 0 then
            universe.settleCommand.distraction = DEFINES_DISTRACTION_BY_ENEMY
            newGroup.set_command(universe.compoundSettleCommand)
        else
            newGroup.destroy()
        end
    end
end

----------------------------------------------------------------------------------------------------------------------
-- Reforged Paranoidal: squads with a goal (AIBrain doctrines) and retreats

-- goal of the squad being moved; scoreGoalLocation reads it (set right before scoring, no closures)
local goalX = 0
local goalY = 0
local goalAvoidDanger = false
local rejectedStep, backtrack

-- closer to the goal is better; unless the squad dashes, it skirts player turrets on the way
local function scoreGoalLocation(map, neighborChunk)
	local dx = neighborChunk.x + 16 - goalX
	local dy = neighborChunk.y + 16 - goalY
	local score = -mSqrt(dx * dx + dy * dy)
    -- Local one-dispatch costs, not a terrain verdict for other groups.
    if neighborChunk == rejectedStep then score = score - 160 end
    if neighborChunk == backtrack then score = score - 48 end
	if goalAvoidDanger then
		score = score - getPlayerTurretCount(map, neighborChunk) * 40
		if neighborChunk[BASE_DETECTION_PHEROMONE] >= MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK then
			score = score - 64
		end
	end
	return score
end

local route = require('ColonyRoute')

local function dispatchGoalStep(map,squad,group,chunk,position,goal,tick)
    local u=map.universe
    u.position.x,u.position.y=position.x,position.y
    if chunk~=-1 and chunk[BASE_DETECTION_PHEROMONE] < MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK*0.1
        and chunk[PLAYER_PHEROMONE] < PLAYER_PHEROMONE_GENERATOR_AMOUNT*0.02 then
        applySpeedBuffToGroup(map,squad,group)
    end
    local cmd = u.compoundMoveCommand
    local distraction = (goal.dash or squad.rabid or squad.kamikaze) and DEFINES_DISTRACTION_NONE or DEFINES_DISTRACTION_BY_DAMAGE
    cmd.commands[2].distraction = distraction
    if not squad.external then goal.moveX,goal.moveY,goal.moveDistraction,goal.holding=position.x,position.y,distraction,nil end
    local attempt = task.issue(map, squad, group, cmd, tick, goal)
    if attempt then
        if goal.journalRaid then field.raidPhase(map,squad,goal,tick,'move') end
        if goal.colonyRecord then goal.dispatched=true end
        if u.colonyMind and goal.kind=='objective' and not goal.issued then goal.walker,goal.walkEpoch=squad.groupNumber,u.colonyEpoch end
        if not squad.external then
            goal.retriedStep,goal.refused,goal.previous=nil,nil,chunk
        end
        task.start(map, squad, group, attempt)
    end
    return true
end

-- Revoking a live mission must also replace the engine command. Do not
-- interrupt an unrelated ordinary command or recycle the paid group.
function field.colony.orders.recall(squad,goal,tick)
    if squad.goal~=goal then return end
    squad.goal=nil
    if squad.localRaid and squad.localRaid.goal==goal then squad.localRaid=nil end
    field.releaseTarget(squad)
    if goal.commandAttempt or goal.dispatched or goal.issued then
        task.stopOwned(squad.map,squad,goal,tick,route.ownsMove)
        if squad.interrupted and squad.watch then intel.finish(squad.map,squad) end
    end
end

local function useful(map,sq,g,tick)
    local spec=aiBrain.TACTICS[sq.tactic]
    if spec and spec.heavy and (not aiBrain.heavyActive(map.universe)
        or (sq.heavyEpoch or 0)~=(map.universe.heavyEpoch or 0)) then return false end
    if g.kind=='stage' then return aiBrain.heavy and aiBrain.heavy.stagingPair(map,sq,tick) end
    if g.fieldChunk then return field.strikeStillUseful(map,g.fieldChunk,g.breach) end
    return aiBrain.usefulGoal(map,g,tick)
end

-- A cancelled assignment must not leave the exact-target lock behind, or
-- reward a pincer that never formed for the later ordinary attack.
local function abandon(map,sq,g,tick,reason)
    if g.journalRaid and not g.issued then field.raidPhase(map,sq,g,tick,reason) end
    if sq.localRaid and sq.localRaid.goal==g then field.finishRaid(map,sq,'unconfirmed',tick) end
    if g.kind=='objective' then field.closeObjective(map,g,g.confirmed,tick) end
    if g.kind=='stage' and sq.waveId and map.ai and aiBrain.heavy then
        aiBrain.heavy.onWaveSquadEnd(map,map.ai,sq)
    end
    if sq.goal~=g then return end
    if sq.scoutRoute and not sq.scoutRoute.tile then sq.scoutRoute.ended=true end
    if sq.feintPlan then sq.feintPlan.ended=true end
    field.releaseTarget(sq)
    sq.goal,sq.waveId=nil,nil
    if sq.learn and not sq.support and not g.issued and not sq.firstFight then
        local assault=aiBrain.TACTICS.assault
        sq.tactic,sq.noise,sq.retreatAt='assault',assault.noise,assault.retreatAt
        if sq.profile then aiBrain.temper(map,sq,true) end
    end
end

-- A native move may still be running when the other arm dies or a route
-- closes. Reuse the one-group rotation, without touching another issuer's
-- command. Colony tickets and campaigns have their own authority checks.
local function reviewMove(map,sq,g,tick)
    if not g.commandAttempt or sq.external or not sq.learn or sq.flight
        or sq.group.state==defines.group_state.finished then return end
    if g.review and tick<g.review and tick<g.untilTick and (sq.orderEpoch or 0)==(map.orderEpoch or 0)
        and field.modeCurrent(map,sq) then return end
    g.review=tick+120
    if not task.groundOrder(sq,g,route.ownsMove) then
        -- A completed attack can lose its native target before dispatch.
        -- In that case preserve normal withdrawal, not a stale lock.
        if g.done and not sq.group.has_command then return end
        sq.interrupted=true
        if sq.watch then intel.finish(map,sq) end
        abandon(map,sq,g,tick,'recheck')
        return
    end
    if g.colonyRecord then return end -- the ticket owns its other vetoes
    if tick<g.untilTick and field.modeCurrent(map,sq)
        and (sq.orderEpoch or 0)==(map.orderEpoch or 0) and attackAllowed(map,tick)
        and (g.kind~='objective' or (not g.done and field.targetLive(map,g))) and useful(map,sq,g,tick) then return end
    if g.issued then
        -- Keep a completed exact goal until goalMove performs its withdrawal.
        field.finishRaid(map,sq,'unconfirmed',tick)
        field.closeObjective(map,g,g.confirmed,tick)
    else
        abandon(map,sq,g,tick,'recheck')
    end
    task.stopOwned(map,sq,g,tick,route.ownsMove)
end

-- End this sortie like a completed precise raid. Ordinary regrouping could
-- immediately return the same group to the defences it just refused.
local function leaveSite(map,squad,tick,threat)
    local g,attempt=squad.goal,squad.commandAttempt
    if squadAttack.retreatSquad(map,squad,nil,threat) then
        squad.regroup=false
        squad.objectiveWithdrawal=true
        squad.disbandTick=tick+1800
        if threat then operations.refused(map,g,threat,tick,true) end
    elseif task.owns(map,squad,squad.group) and squad.goal==g and attempt==squad.commandAttempt then
        -- No safe step. Cancel the live approach now, not a rotation later.
        -- A hand-off in either native call wins over our disband request.
        if g and g.commandAttempt and squad.group.state~=defines.group_state.finished
            and not task.stopOwned(map,squad,g,tick,route.ownsMove) then return end
        squad.goal=nil
        squad.disbandTick,squad.nextCommandTick=tick,tick+1
        if threat then operations.refused(map,g,threat,tick,false) end
    end
end

-- Moves a squad towards squad.goal. Returns false when the goal is reached or dropped
-- (the caller then continues with the ordinary scent-following attack).
local function goalMove(map, squad, group, chunk, groupPosition)
	local goal = squad.goal
	local universe = map.universe
	local tick = game.tick
    if not squad.external and not useful(map,squad,goal,tick) then
        abandon(map,squad,goal,tick,'recheck')
        return false
    end
    if goal.operation then
        local consumed,withdraw=operations.drive(map,squad,goal,tick)
        if consumed then return true end
        if withdraw then
            leaveSite(map,squad,tick,withdraw)
            return true
        end
        if not squad.goal then return false end
        goal = squad.goal -- a waiting reserve can have taken local guard duty
    end
    if goal.courier or goal.receipt or goal.relief or goal.recon then
        local admitted,veto=intel.authorised(map,squad,goal,tick)
        if not admitted then
            local threat=veto or (goal.receipt and operations.withdrawal(map,squad,goal,tick))
            if threat then leaveSite(map,squad,tick,threat); return true end
            squad.goal=nil
            return false
        end
    end
    if goal.kind == "objective" then
        if goal.confirmed or goal.done or goal.untilTick <= tick or not field.targetLive(map,goal) then
            field.finishRaid(map, squad, "unconfirmed", tick)
            field.closeObjective(map, goal, goal.confirmed, tick)
            field.releaseTarget(squad)
            squad.goal = nil
            leaveSite(map,squad,tick)
            return true
        end
    end
    if goal.untilTick<tick or (not squad.external and goal.untilTick==tick) then
        abandon(map,squad,goal,tick,'expired')
        return false
    end
    if goal.colonyPath then
        local via=route.current(map,goal,tick,aiBrain) and route.waypoint(goal.colonyPath,groupPosition)
        if via then
            local pos=findMovementPosition(map.surface,via)
            if pos and math.floor(pos.x/32)==math.floor(via.x/32) and math.floor(pos.y/32)==math.floor(via.y/32) then
                return dispatchGoalStep(map,squad,group,chunk,pos,goal,tick)
            end
            via=false
        end
        if via==false then field.colony.orders.routeLost(map,goal,tick);return false end
    end
	local dx = goal.x - groupPosition.x
	local dy = goal.y - groupPosition.y
	local distance = mSqrt(dx * dx + dy * dy)
	local kind = goal.kind
	if distance <= goal.reach then
        if goal.relief then
            goal.holding=true
            task.issue(map,squad,group,{type=defines.command.stop,ticks_to_wait=120,
                distraction=DEFINES_DISTRACTION_BY_ENEMY},tick,goal)
            return true
        end
        if goal.courier then
            -- Let the witness itself reach the seat, not just its group.
            squad.nextCommandTick=tick+60
            return true
        end
        if not aiBrain.recheckRaid(map, goal, squad) then
            abandon(map,squad,goal,tick,'recheck')
            -- Few guns, but too strong for this squad: one other weak spot nearby.
            if goal.outgunned and squad.learn and not squad.weighed and not squad.goal and task.owns(map,squad,group) then
                local entry = aiBrain.pickWeakTarget(map, groupPosition.x, groupPosition.y, 16 * 32)
                if entry and entry.chunk ~= goal.targetChunk then
                    squad.weighed = true
                    squad.goal = {kind = 'strike', x = entry.chunk.x+16, y = entry.chunk.y+16, reach = 40,
                        weakSite = entry.chunk, epoch = universe.frontRevision, untilTick = tick+10800}
                    field.commitTarget(squad,entry.chunk)
                    return squadAttack.goalMove(map, squad, group, chunk, groupPosition)
                end
            end
            return false
        end
        if kind == "objective" then
            local attempt = task.issue(map, squad, group,
                {type = defines.command.attack, target = goal.entity, distraction = DEFINES_DISTRACTION_NONE}, tick, goal)
            if attempt then
                field.beginRaid(map, squad, goal, tick)
                if map.ai then map.ai.lastTactic = squad.tactic end
                task.start(map, squad, group, attempt)
            end
            return true
        elseif kind == "strike" then
			-- hit the target area itself
			squad.goal = nil
			local targetPosition = universe.position
			targetPosition.x = goal.x
			targetPosition.y = goal.y
			if not squad.rabid then
				squad.frenzy = true
				squad.frenzyPosition.x = groupPosition.x
				squad.frenzyPosition.y = groupPosition.y
			end
            local attempt = task.issue(map, squad, group, universe.compoundAttackCommand, tick)
            if attempt then
                if not squad.external then
                    goal.commandAttempt=attempt
                    field.beginRaid(map, squad, goal, tick)
                    if map.ai then map.ai.lastTactic = squad.tactic end
                end
                task.start(map, squad, group, attempt)
            end
			return true
		elseif kind == "ambush" then
			-- wait for the player or a train to come by
			squad.goal = nil
			local wait = goal.wait or 10800
            if not task.issue(map, squad, group, {type = defines.command.stop, ticks_to_wait = wait,
                distraction = DEFINES_DISTRACTION_BY_ENEMY}, tick) then return true end
			squad.checkTick = tick + wait + 18000
            -- The wait can last five minutes. Choose from the group's actual
            -- position *after* waiting, not from yesterday's target shortlist.
            squad.pendingGoal = {kind = 'afterAmbush', epoch = universe.frontRevision,
                untilTick = tick + wait + 5 * 3600}
			return true
		elseif kind == "stage" then
			if aiBrain.heavy and aiBrain.heavy.onStageReached(map, squad, group, tick) then
				return true	-- holding until the other arm arrives
			end
            if squad.goal~=goal then
                return goalMove(map,squad,group,chunk,groupPosition) -- both arms can strike
            end
            abandon(map,squad,goal,tick,'recheck')
            return false
		end
        if kind == 'approach' and squad.scoutRoute then aiBrain.reachedProbe(map, squad, goal, tick) end
		-- approach waypoint reached (or a stage of a wave that is gone): attack from here
		squad.goal = nil
		return false
	end

    -- A valid landing is not proof of progress. A group can finish native
    -- moves on alternating sides of the same cliff. Bound this detour, but
    -- reset it for a new leg or meaningful progress towards this leg.
    local stalled = false
    if not squad.external then
        if goal.walkX~=goal.x or goal.walkY~=goal.y or distance < goal.closest-8 then
            goal.walkX,goal.walkY,goal.closest,goal.detours=goal.x,goal.y,distance,0
        elseif not goal.retriedStep then
            goal.detours = goal.detours+1
            stalled = goal.detours >= 6
        end
        rejectedStep = goal.refused
        if goal.detours>0 then backtrack=goal.previous end
    end
	goalX = goal.x
	goalY = goal.y
	goalAvoidDanger = not goal.dash
	local x, y = positionToChunkXY(groupPosition)
	local stepChunk, stepDirection, nextStepChunk, nextStepDirection = scoreNeighborsForRetreat(chunk,
		getNeighborChunks(map, x, y), scoreGoalLocation, map, squad, tick)
    rejectedStep,backtrack=nil,nil
	local targetPosition = universe.position
	if (distance < 72) or (stepChunk == -1) then
		-- close, or no registered chunk around (water, unscanned land): straight there
		targetPosition.x = goal.x
		targetPosition.y = goal.y
	else
		positionFromDirectionAndFlat(stepDirection, groupPosition, targetPosition)
		if nextStepChunk ~= -1 then
			positionFromDirectionAndFlat(nextStepDirection, targetPosition, universe.position2)
			targetPosition = universe.position2
		end
	end
    -- Finish the approach outside the defended building. Otherwise a final
    -- move into the wall can consume the whole fight before the forward
    -- cover check and the operation's attack_area order ever get a turn.
    if not squad.external and goal.retriedStep and (distance<72 or stepChunk==-1) then
        -- Retry a different point inside reach, not the same occupied centre.
        local side=squad.groupNumber%2==0 and 1 or -1
        local offset=math.max(0,goal.reach-10)*0.7071/distance
        targetPosition.x,targetPosition.y=goal.x-(dx+side*dy)*offset,goal.y-(dy-side*dx)*offset
    elseif goal.operation and goal.final and (targetPosition.x-goal.x)^2+(targetPosition.y-goal.y)^2 < 24^2 then
        local offset=24/distance -- inside reach 36, with room for collision correction
        targetPosition.x,targetPosition.y=goal.x-dx*offset,goal.y-dy*offset
    end
    local position = not stalled and findMovementPosition(map.surface, targetPosition)
	if not position then
        if not stalled and not squad.external and distance >= 72 and stepChunk ~= -1 and nextStepChunk == -1 then
            field.edgeRefused(map, squad, chunk, stepChunk, tick)
        end
        if not stalled and not goal.retriedStep then
            goal.retriedStep = true
            if not squad.external and distance>=72 and stepChunk~=-1 then
                goal.refused = nextStepChunk~=-1 and nextStepChunk or stepChunk
            end
            squad.nextCommandTick = tick + 60
            return true -- consider an alternative on the next dispatch, never in this tick
        end
        if goal.operation then
            intel.obstacle(map,squad,tick)
            local w=squad.watch
            -- Failure to reach a guarded position is not permission for
            -- the reserve or an isolated arm to charge there on scent.
            if w and w.site and (w.role=='reserve' or w.site.cover>=3 or goal.bypass) then
                goal.refusal='no-step'
                leaveSite(map,squad,tick,w.site)
                return true
            end
        elseif not squad.external then aiBrain.failedApproach(map,squad,goal,chunk,tick) end
        abandon(map,squad,goal,tick,'no-step')
		return false
	end
	return dispatchGoalStep(map,squad,group,chunk,position,goal,tick)
end

local function scoreRetreatLocation(map, neighborChunk)
	return -neighborChunk[BASE_DETECTION_PHEROMONE]
		- getDeathGenerator(map, neighborChunk)
		- (neighborChunk[PLAYER_PHEROMONE] * PLAYER_PHEROMONE_MULTIPLER)
		- (getPlayerBaseGenerator(map, neighborChunk, BASE_PHEROMONE) * 1000)
end

local function handedOff(sq,group)
    return task.handedOff(sq,group,route.ownsMove)
end

function squadAttack.groundControl(sq)
    if not sq.learn or sq.flight or sq.external or not sq.onTheWay then return true end
    local lost,observed=handedOff(sq,sq.group)
    if not lost then return true,observed end
    sq.interrupted=true
    return false
end

-- A non-colliding point can be absent, or be displaced towards the guns.
-- Try one other first step, using the same passability and scent rules. No
-- path requests, no new search in an ordinary casualty-triggered retreat.
local function sideExit(map,chunk,x,y,origin,first,second,score)
    local neighbors=getNeighborChunks(map,x,y)
    local best,value=nil,-math.huge
    for i=1,8 do
        local c=neighbors[i]
        if c~=-1 and c~=first and c~=second and (chunk==-1 or mapUtils.canMoveChunkDirection(map,i,chunk,c)) then
            local v=score(map,c)
            if v>value then best,value=i,v end
        end
    end
    if best then
        local p=map.universe.position
        positionFromDirectionAndFlat(best,origin,p)
        return findMovementPosition(map.surface,p)
    end
end

-- Pulls a beaten squad two chunks back from the fight; after a short pause it regroups (squadDispatch).
function squadAttack.retreatSquad(map, squad, beatenRaid, threat)
	local group = squad.group
    if not task.owns(map,squad,group) or squad.interrupted or handedOff(squad,group) then return false end
	local universe = map.universe
	local groupPosition = group.position
	local x, y = positionToChunkXY(groupPosition)
	local chunk = getChunkByXY(map, x, y)
    local score=scoreRetreatLocation
    local dx,dy
    if threat then
        -- Do not mistake a low-scent square beyond the new guns for an exit.
        dx,dy=groupPosition.x-threat.x,groupPosition.y-threat.y
        score=function(m,c)
            if (c.x-x)*dx+(c.y-y)*dy<0 then return -math.huge end
            return scoreRetreatLocation(m,c)
        end
    end
	local exitChunk, exitDirection, nextExitChunk, nextExitDirection = scoreNeighborsForRetreat(chunk,
		getNeighborChunks(map, x, y), score, map)
	if exitChunk == -1 then
		return false
	end
	local targetPosition = universe.position
    positionFromDirectionAndFlat(exitDirection,groupPosition,targetPosition)
    local destination=targetPosition
    if nextExitChunk~=-1 then
        destination=universe.position2
        positionFromDirectionAndFlat(nextExitDirection,targetPosition,destination)
    end
    local position=findMovementPosition(map.surface,destination)
    if threat then
        local function safer(p)
            return p and (p.x-threat.x)^2+(p.y-threat.y)^2>dx*dx+dy*dy
        end
        if not safer(position) and nextExitChunk~=-1 then position=findMovementPosition(map.surface,targetPosition) end
        if not safer(position) then position=sideExit(map,chunk,x,y,groupPosition,exitChunk,nextExitChunk,score) end
        if not safer(position) then return false end
    end
    if not position then return false end
	squad.retreated = (squad.retreated or 0) + 1
	squad.status = SQUAD_RETREATING
	squad.regroup = true
	squad.follows = nil	-- a beaten second echelon rests before it regroups
	squad.frenzy = false
    -- Only now has the ordinary retreat found an exit. A failed attempt
    -- must leave the still-fighting exact raid open, including for a win.
    local withdrawing = squad.goal
    if squad.scoutRoute and not squad.scoutRoute.tile then squad.scoutRoute.ended=true end
    if squad.feintPlan then squad.feintPlan.ended=true end
    if squad.waveId and map.ai and aiBrain.heavy then
        aiBrain.heavy.onWaveSquadEnd(map,map.ai,squad)
        squad.waveId=nil
    end
    field.releaseTarget(squad)
    field.finishRaid(map, squad, beatenRaid and beatenRaid == squad.localRaid and "repelled" or "unconfirmed", game.tick)
    if squad.goal and squad.goal.kind == "objective" then
        field.closeObjective(map, squad.goal, false, game.tick)
    end
	squad.goal = nil
    -- Closing a colony ticket can issue a synchronous recall. It may
    -- already have lost this group, in which case no retreat is ours.
    if not task.owns(map,squad,group) or squad.interrupted then return false end
    if handedOff(squad,group) then squad.interrupted=true; return false end
    if not task.issue(map, squad, group, {
		type = defines.command.compound,
		structure_type = defines.compound_command.return_last,
		commands = {
			{type = defines.command.go_to_location, destination = {x = position.x, y = position.y}, radius = 6,
			 distraction = DEFINES_DISTRACTION_NONE},
			{type = defines.command.stop, ticks_to_wait = 900 + mRandom(900), distraction = DEFINES_DISTRACTION_BY_ENEMY}
		}
    }, game.tick) then return false end
    if withdrawing and withdrawing.journalRaid and not withdrawing.issued then field.raidPhase(map,squad,withdrawing,game.tick,'retreat') end
	aiBrain.debugPrint(map, tostring(squad.tactic) .. " squad retreats after losing " .. tostring(squad.losses) .. "/"
		.. tostring(squad.startSize) .. " [gps=" .. math.floor(groupPosition.x) .. "," .. math.floor(groupPosition.y) .. "," .. map.surface.name .. "]")
	return true
end

-- The index holds the last dispatch chunk, not necessarily either army's
-- present position. Don't merge back at the battle site after retreating.
local function findRegroupPartner(map, squad)
    local chunk=mapUtils.getChunkByPosition(map,squad.group.position)
    if chunk==-1 then return end
    local tick=game.tick
    local function suitable(other)
        local group=other.group
        if other==squad or other.settlers or other.flight or other.excluded or other.merged or other.external
            or other.interrupted or other.support or other.status==SQUAD_RETREATING or other.status==SQUAD_BUILDING
            or other.disbandTick<=tick or not task.owns(map,other,group) or not group.is_script_driven
            or group.force.name~='enemy' or not field.modeCurrent(map,other)
            or (other.orderEpoch or 0)~=(map.orderEpoch or 0) then return end
        local x,y=positionToChunkXY(group.position)
        if math.abs(x-chunk.x)>constants.CHUNK_SIZE or math.abs(y-chunk.y)>constants.CHUNK_SIZE then return end
        local g=other.goal or (other.localRaid and other.localRaid.goal)
        if other.watch and other.watch.courier then return end
        if not g then return not handedOff(other,group) end
        if g.withdraw or g.done or (g.untilTick and tick>=g.untilTick) then return end
        if g.colonyRecord and not field.colony.orders.owner(map,other,g,tick) then return end
        return not g.commandAttempt or group.state==defines.group_state.finished or task.groundOrder(other,g,route.ownsMove)
    end
	for _, other in pairs(getSquadsOnChunk(map, chunk)) do
		if suitable(other) then
			return other
		end
	end
	local neighbors = getNeighborChunks(map, chunk.x, chunk.y)
	for i = 1, 8 do
		local neighbor = neighbors[i]
		if neighbor ~= -1 then
			for _, other in pairs(getSquadsOnChunk(map, neighbor)) do
				if suitable(other) then
					return other
				end
			end
		end
	end
	return nil
end

local function attackMove(map, squad)
	if not squad then
		return
	end	

    local universe = map.universe
    local targetPosition = universe.position
    local targetPosition2 = universe.position2

    local group = squad.group

    local surface = map.surface
    local position
    local groupPosition = group.position
    local x, y = positionToChunkXY(groupPosition)
    local chunk = getChunkByXY(map, x, y)
    local attackScorer = scoreAttackLocation
    if squad.kamikaze then
        attackScorer = scoreAttackKamikazeLocation
    end
    local externalGoal = squad.external and squad.goal and squad.goal.kind == "strike"
    local brainOn = not squad.external and field.modeCurrent(map, squad)
    local huntByDay = squad.vengence and universe.allowDaytimePlayerHunting
    if not attackAllowed(map, game.tick, huntByDay) then
        if not squad.retreated and squadAttack.retreatSquad(map, squad) then
            squad.regroup = false
        else
            squad.disbandTick = game.tick
        end
        return
    end
    -- A recommendation and a live engine order are distinct. Before any
    -- new approach/attack, revalidate its owner, epoch and protected target.
    local g = squad.goal
    if g and g.colonyRecord and not g.confirmed and (not field.colony.orders.owner(map,squad,g,game.tick)
        or not field.colonyTargetLive(map,g)) then
        field.finishRaid(map,squad,"unconfirmed",game.tick)
        field.closeObjective(map,g,false,game.tick)
        squad.goal=nil
        if not group.valid then return end
    end
    local doctrine = aiBrain.TACTICS[squad.tactic]
    if not externalGoal and (not brainOn or (squad.learn and (squad.orderEpoch or 0) ~= (map.orderEpoch or 0))
            or (doctrine and doctrine.heavy and (not aiBrain.heavyActive(universe)
            or (squad.heavyEpoch or 0) ~= (universe.heavyEpoch or 0)))) then
        if squad.goal and squad.goal.kind == "objective" then
            field.closeObjective(map, squad.goal, false, game.tick)
        end
        field.releaseTarget(squad)
        squad.goal, squad.pendingGoal = nil, nil
    end
    if brainOn and squad.watch and intel.home(map,squad,game.tick) then return end
    local pending = squad.pendingGoal
    if not squad.goal and pending and pending.kind == 'afterAmbush' then
        squad.pendingGoal = nil
        if not squad.retreated and pending.epoch == universe.frontRevision and game.tick < pending.untilTick then
            local entry = aiBrain.pickWeakTarget(map, groupPosition.x, groupPosition.y, 16 * 32)
            if entry then
                squad.goal = {kind = 'strike', x = entry.chunk.x+16, y = entry.chunk.y+16, reach = 40,
                    weakSite = entry.chunk, epoch = pending.epoch, untilTick = pending.untilTick}
                field.commitTarget(squad,entry.chunk)
            end
        end
    end
    if not squad.goal then field.finishRaid(map, squad, "unconfirmed", game.tick) end

	-- Explicit orders are independent of doctrine, but still pass the attack admission above.
	if externalGoal or (brainOn and (squad.goal or squad.pendingGoal)) then
		if not squad.goal then
			squad.goal = squad.pendingGoal
			squad.pendingGoal = nil
		end
		processCompression(map, squad, chunk, true)
		addSquadToChunk(map, chunk, squad)
		if goalMove(map, squad, group, chunk, groupPosition) then
			return
		end
	end
		
	if (chunk ~= -1) and (chunk[PLAYER_PHEROMONE] == 0) and (chunk[BASE_DETECTION_PHEROMONE] == 0) then
        -- A finished group is dispatched before the stuck-order timeout.
        -- Let a lost trail reappear, but don't occupy an assault slot for
        -- forty minutes waiting for a command that was never issued. This
        -- holds for every squad: revenge, second echelon and classic mode too.
        squad.idleUntil=squad.idleUntil or game.tick+600
        if game.tick>=squad.idleUntil then squad.disbandTick=game.tick
        else squad.nextCommandTick=math.min(squad.idleUntil,game.tick+60) end
        return
	end
		
	-- bridgehead: a squad that destroyed enough turns part of itself into a nest (heavy script)
	if not squad.hasSpiders and squad.kills and (squad.kills - (squad.bridgeheadKills or 0) > 5) and aiBrain.heavyScriptsAllowed(universe) then
	
		if surface.count_entities_filtered({
			position={groupPosition.x, groupPosition.y},
			radius = 20,
			force=universe.activePlayerForces,
			limit=1
			}) == 0 then
			
			partiallySettleHere(map, group, squad, 6)
            if not task.owns(map, squad, group) then return end
			squad.bridgeheadKills = squad.kills
				--return
		end	
	end
	
	processCompression(map, squad, chunk, true)

	if squad.chunk and (squad.chunk ~= -1) then
		addDeathGenerator(map, squad.chunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)			--FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT)
	end	

    addSquadToChunk(map, chunk, squad)
    addMovementPenalty(squad, chunk)
    squad.frenzy = (squad.frenzy and (euclideanDistanceNamed(groupPosition, squad.frenzyPosition) < 100))
    local attackChunk, attackDirection,
        nextAttackChunk, nextAttackDirection = scoreNeighborsForAttack(map,
                                                                       chunk,
                                                                       getNeighborChunks(map, x, y),
                                                                       attackScorer,
                                                                       brainOn and squad.noise,
                                                                       squad.prevAttackChunk,
                                                                       brainOn and squad, game.tick)
	-- The trail ends only without both scents: hunters follow the player far from any base.
	if (attackChunk ~= -1) and (attackChunk[BASE_DETECTION_PHEROMONE] == 0) and (attackChunk[PLAYER_PHEROMONE] == 0) then
		if (nextAttackChunk == -1) or ((nextAttackChunk[BASE_DETECTION_PHEROMONE] == 0)
			and (nextAttackChunk[PLAYER_PHEROMONE] == 0)) then
			squad.disbandTick = game.tick
		end	
	end

    if brainOn then
        -- Retain the scent test for the full route even if this command
        -- only covers the first tile after a failed two-tile landing.
        if squad.prevAttackChunk==chunk and squad.shortOf==nextAttackChunk then nextAttackChunk=-1 end
        squad.prevAttackChunk,squad.shortOf = chunk,nil
    end
    local cmd
	local cmd_type = "wander"
    if (attackChunk == -1) then
        task.issue(map, squad, group, universe.wonderCommand)
        return
    elseif (nextAttackChunk ~= -1) then
        attackChunk = nextAttackChunk
        positionFromDirectionAndFlat(attackDirection, groupPosition, targetPosition)
        positionFromDirectionAndFlat(nextAttackDirection, targetPosition, targetPosition2)
        position = findMovementPosition(surface, targetPosition2)
    else
        positionFromDirectionAndFlat(attackDirection, groupPosition, targetPosition)
        position = findMovementPosition(surface, targetPosition)
    end

    if not position then
        if brainOn then
            if nextAttackChunk == -1 then field.edgeRefused(map, squad, chunk, attackChunk, game.tick)
            else squad.shortOf = nextAttackChunk end
        end
        task.issue(map, squad, group, universe.wonderCommand)
        return
    else
        targetPosition.x = position.x
        targetPosition.y = position.y
        if nextAttackChunk ~= -1 then
            addDeathGenerator(map, nextAttackChunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)		--FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT)
        else
            addDeathGenerator(map, attackChunk, SQUAD_PATH_DEATH_PHEROMONE_GENERATOR_AMOUNT)			--FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT)
        end
    end

	if (chunk ~= -1) then
		if (chunk[BASE_DETECTION_PHEROMONE] < (MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK*0.1)) then
			if chunk[PLAYER_PHEROMONE] < (PLAYER_PHEROMONE_GENERATOR_AMOUNT*0.02) then
				applySpeedBuffToGroup(map, squad, group)
			-- else
				-- game.print(chunk[PLAYER_PHEROMONE].."[gps=" .. group.position.x .. "," .. group.position.y .."]")	-- debug
			end
		end
	end	
	
    if (chunk ~= -1) and (getPlayerBaseGenerator(map, chunk) ~= 0) then
		cmd_type = "attack"
	elseif (attackChunk ~= -1) and (getPlayerBaseGenerator(map, attackChunk) ~= 0) then
		cmd_type = "attack"
	elseif squad.kills and (squad.kills>0) then
		cmd_type = "attack"
    else
		cmd_type = "move"
    end
    if cmd_type == "attack" and brainOn
        and squadAttack.reconsider(map, squad, group, chunk, groupPosition, targetPosition) then return end
	
	if cmd_type == "attack" then
		cmd = universe.compoundAttackCommand
       if not squad.rabid then
            squad.frenzy = true
            squad.frenzyPosition.x = groupPosition.x
            squad.frenzyPosition.y = groupPosition.y
        end		
        local attempt = task.issue(map, squad, group, cmd, game.tick)
        if not task.start(map, squad, group, attempt) then return end
        if squad.hasSpiders then -- spiders ignore group attacks
            for _, entity in pairs(group.members) do
                if entity.valid and entity.prototype.type == "spider-unit" then
                    local member = entity.commandable
                    if member and member.parent_group == group and squad.commandAttempt == attempt then member.set_command(cmd) end
                end
            end
        end
	elseif cmd_type == "move" then
        cmd = universe.compoundMoveCommand
		if (attackChunk ~= -1) and (chunk ~= -1) and (chunk[BASE_DETECTION_PHEROMONE] >= attackChunk[BASE_DETECTION_PHEROMONE]) then			
            cmd.commands[2].distraction = DEFINES_DISTRACTION_BY_ANYTHING
		elseif squad.rabid or squad.frenzy then
            cmd.commands[2].distraction = DEFINES_DISTRACTION_BY_ANYTHING
        else
            cmd.commands[2].distraction = DEFINES_DISTRACTION_BY_ENEMY
        end
        local attempt = task.issue(map, squad, group, cmd, game.tick)
        if not task.start(map, squad, group, attempt) then return end
	elseif cmd_type == "wander" then
        task.issue(map, squad, group, universe.wonderCommand, game.tick)
	end
	
    if brainOn and squad.tactic and map.ai and group.valid then map.ai.lastTactic = squad.tactic end

	-- DEBUG
	-- if not squad.debugPath then
		-- squad.debugPath = {}
	-- end
	
	-- local lineColor = {0, 1, 0}
	-- if squad.frenzy then
		-- lineColor = {1, 0.5, 0}
	-- elseif squad.rabid then	
		-- lineColor = {1, 1, 0}
	-- elseif squad.kamikaze then
		-- lineColor = {1, 0, 0}
	-- end		
	-- squad.debugPath[#squad.debugPath+1] = rendering.draw_line{surface = group.surface, from = group.position, to = targetPosition, color = lineColor, width = 2}
	-- squad.debugPath[#squad.debugPath+1] = rendering.draw_text{text = (tostring((#squad.debugPath+1)*0.5).."("..targetPosition.x..","..targetPosition.y..")"), surface = group.surface, target = targetPosition, color = lineColor, scale = 3}	
	-- DEBUG
	
end

local function buildMove(map, squad)
	if not squad then
		return
	end	
    local group = squad.group
	settleHere(map, group, squad, true)

    -- local universe = map.universe
    -- local position = universe.position
    -- local groupPosition = findMovementPosition(map.surface, group.position)

    -- if not groupPosition then
        -- groupPosition = group.position
    -- end
    -- position.x = groupPosition.x
    -- position.y = groupPosition.y

    -- group.set_command(universe.compoundSettleCommand)
	-- squad.onTheWay = true
 	-- squad.checkTick = game.tick + 18000	-- some groups get stuck 	
end

-- the living first echelon of a following squad
function squadAttack.leadOf(map, squad)
    local lead = map.universe.groupNumberToSquad[squad.follows]
    if lead and lead.map==map and not lead.merged and task.owns(map,lead,lead.group) then return lead end
end

-- The first echelon fights, retreats or is gone: do not finish the old walk.
function squadAttack.leadChanged(map, squad)
    local lead = squadAttack.leadOf(map, squad)
    return not lead or lead.retreated or lead.engageX
end

-- The second echelon (libs/SquadRanks.lua) walks some twenty tiles behind the
-- first and joins it at the first contact. True if this dispatch is used up.
function squadAttack.follow(map, squad)
    local tick, group = game.tick, squad.group
    if not task.owns(map,squad,group) then return true end
    if not field.modeCurrent(map,squad) or (squad.orderEpoch or 0)~=(map.orderEpoch or 0)
        or not attackAllowed(map,tick) then
        squad.follows=nil
        return false
    end
    local lead = squadAttack.leadOf(map, squad)
    if lead and lead.retreated then
        squad.follows=nil
        if squadAttack.retreatSquad(map,squad) or squad.interrupted or squad.status==SQUAD_RETREATING
            or not task.owns(map,squad,group) then return true end
        -- No way back: wait here as long as a retreat takes, then regroup.
        -- Never go on alone against the guns that beat the first echelon.
        squad.retreated = (squad.retreated or 0)+1
        squad.status, squad.regroup = SQUAD_RETREATING, true
        task.issue(map,squad,group,{type=defines.command.stop,ticks_to_wait=900+mRandom(900),
            distraction=DEFINES_DISTRACTION_BY_ENEMY},tick)
        return true
    end
    local front = lead and lead.group.position
    if front then squad.front={x=front.x,y=front.y} end
    local contact = (squad.engageX and {x=squad.engageX,y=squad.engageY})
        or (lead and lead.engageX and {x=lead.engageX,y=lead.engageY})
    if contact or not lead then
        -- the first echelon fights, or is gone: strike there
        squad.follows=nil
        local p = contact or squad.front
        if p then squad.goal={kind='strike',x=p.x,y=p.y,reach=24,untilTick=tick+10800} end
        return false
    end
    local p = group.position
    local x, y = positionToChunkXY(p)
    local chunk = getChunkByXY(map, x, y)
    processCompression(map, squad, chunk, true)
    if not group.valid then return true end
    if chunk~=-1 then
        addSquadToChunk(map, chunk, squad)
        if chunk[BASE_DETECTION_PHEROMONE] < MAX_BASE_DETECTION_PHEROMONES_IN_CHUNK*0.1
            and chunk[PLAYER_PHEROMONE] < PLAYER_PHEROMONE_GENERATOR_AMOUNT*0.02 then
            applySpeedBuffToGroup(map,squad,group)
        end
    end
    local dx, dy = front.x-p.x, front.y-p.y
    local distance = mSqrt(dx*dx+dy*dy)
    local spot
    if distance>32 then
        local k = (distance-20)/distance
        spot = findMovementPosition(map.surface, {x=p.x+dx*k,y=p.y+dy*k})
    end
    local cmd
    if spot then
        cmd = {type=defines.command.go_to_location,destination={x=spot.x,y=spot.y},radius=8,
            distraction=DEFINES_DISTRACTION_BY_DAMAGE}
    else
        cmd = {type=defines.command.stop,ticks_to_wait=90,distraction=DEFINES_DISTRACTION_BY_ENEMY}
    end
    local attempt = task.issue(map,squad,group,cmd,tick)
    if spot then task.start(map,squad,group,attempt) end
    return true
end

-- DEBUG
local function clearDebugLines(squad)
	if not squad.debugPath then
		return
	end
	local debugLen = #squad.debugPath + 0
	for i=1,debugLen do
		if squad.debugPath[i] then
			squad.debugPath[i].destroy()
		end	
	end
	squad.debugPath = {}
end
-- DEBUG

-- Remember the last fresh empty table; never persist a scheduler cache.
local compactedSquads
local function disbandSquad(universe, squads, groupId)
	local squad = squads[groupId]
    if not squad or squad.closing then return end
    local keep=handedOff(squad,squad.group)
    if keep then squad.interrupted=true end
    squad.closing = true
    local map = squad.map
    if map and squad.colonySlot then field.colony.orders.dropped(map, squad, game.tick) end
	if map and map.surface.valid and universe.maps[map.surface.index] == map and (squad.learn or squad.flight) then
		aiBrain.onSquadEnd(map, squad, game.tick)	-- what the AI learns from this squad
	end
	if not squad.excluded then
		if squad.settlers then
			universe.builderCount = universe.builderCount - 1
		else
			universe.squadCount = universe.squadCount - 1
		end
	end	
	if squad.map then
		removeSquadFromChunk(squad.map, squad)
		local group = squad.group
		if group and group.valid then
			squadCompression.squadDecompress(universe, group.surface, squad, group, nil, true)
            if not keep then group.destroy() end
		end	
		clearDebugLines(squad)	-- DEBUG
		clearComresseData(universe, squad)
	end	
    universe.builderSquads[squad] = nil
    if squads[groupId] == squad then squads[groupId] = nil end
	compactedSquads = nil
end

squadAttack.goalMove = goalMove

-- Hands the units over to a nearby attack squad; true if this squad is gone.
-- keep: the squad stays as it is if nobody could be handed over.
function squadAttack.joinPartner(map, squad, keep)
	local universe = map.universe
	local group = squad.group
	local partner = findRegroupPartner(map, squad)
	if partner then
		local members = group.members
		local partnerGroup = partner.group
		local record = (partner.colonySlot or partner.colonyMission) and field.colony.orders.regroupRecord(map, partner, game.tick)
        local moved = 0
        for i = 1, #members do
            local units,packed=task.transfer(universe,members[i],group,partnerGroup)
            moved=moved+units
            if packed then partner.compressed=true end
        end
        if moved>0 then
            if record and record==field.colony.orders.regroupRecord(map,partner,game.tick) then
                colonyOutcome.reinforce(record,squad,moved)
            end
            squad.merged=true
            -- After regrouping a death can no longer be attributed to the
            -- original recruiting nest or an unmixed courier patrol.
            partner.mutationSource,partner.mixedUnits=nil,true
            if partner.scoutRoute and not partner.scoutRoute.tile then partner.scoutRoute.ended=true end
            if partner.watch then partner.watch.mixed=true; partner.watch.outcome=nil end
        end
        if moved>0 and partner.startSize then partner.startSize=partner.startSize+moved end
        -- the second echelon is back in the first: do not count these units twice
        if moved>0 and partner.rearSize and squad.rearOf==partner.groupNumber then
            partner.rearSize=math.max(0,partner.rearSize-moved)
        end
        if moved==0 and keep then return false end
        -- Disband unlinks any untransferred carriers, queuing their packs.
        -- No replacement group, second charge or fictitious reinforcement.
        if moved>0 then aiBrain.debugPrint(map, tostring(squad.tactic) .. " squad joins a " .. tostring(partner.tactic) .. " squad (" .. moved .. " units)") end
		disbandSquad(universe, universe.groupNumberToSquad, squad.groupNumber)
		return true
	end
	return false
end

-- An approach from another side of the home nest than the guns at x, y.
function squadAttack.anotherSide(map, squad, x, y)
	if squad.originX then
		local originChunk = getChunkByXY(map, math.floor(squad.originX / 32) * 32, math.floor(squad.originY / 32) * 32)
		if originChunk ~= -1 then
			local excludeSector
			if x then
				excludeSector = aiBrain.sectorOf(x - squad.originX, y - squad.originY)
			end
			local goal, sector = aiBrain.pickApproach(map, originChunk, "best", nil, excludeSector)
			if goal then
				goal.kind = "approach"
				goal.reach = 48
				goal.untilTick = game.tick + 3 * 3600
				squad.goal = goal
				squad.goalSector = sector
				aiBrain.debugPrint(map, tostring(squad.tactic) .. " squad tries another side [gps=" .. math.floor(goal.x) .. "," .. math.floor(goal.y) .. "," .. map.surface.name .. "]")
				return true
			end
		end
	end
	return false
end

-- An ordinary assault at the edge of the base, before the first contact: guns
-- too strong for the squad make it join another one or try another side. Once
-- per squad, then it attacks anyway. True if this dispatch is used up.
function squadAttack.reconsider(map, squad, group, chunk, from, target)
    if squad.weighed or squad.goal or squad.engageX or squad.retreated or squad.support or squad.rearOf
        or squad.hasSpiders or squad.undergoundAttack or squad.colonySlot or squad.colonyMission
        or squad.campaignAssigned or squad.waveId or chunk == -1
        or not (squad.learn or squad.vengence) then return false end
    -- the target is a shared table: goalMove can overwrite it
    local x, y = target.x, target.y
    local cover = intel.cover(map, target)
    if cover == 0 then return false end
    aiBrain.noteCover(mapUtils.getChunkByPosition(map, target), cover, game.tick)
    if not aiBrain.outgunned(squad, cover, 2) then return false end
    squad.weighed = true
    -- a squad with a second echelon does not leave it behind
    if not squad.rearSize and squadAttack.joinPartner(map, squad, true) then return true end
    if squadAttack.anotherSide(map, squad, x, y) then
        squad.frenzy = false
        local goal = squad.goal
        if goalMove(map, squad, group, chunk, from) or not task.owns(map, squad, group) then return true end
        if squad.goal == goal then squad.goal = nil end
    end
    target.x, target.y = x, y
    return false
end

-- A squad back from a retreat joins a nearby attack squad, or comes again from another side.
local function regroupSquad(map, squad)
	if squadAttack.joinPartner(map, squad) then return true end
	squadAttack.anotherSide(map, squad, squad.engageX, squad.engageY)
	squad.status = SQUAD_RAIDING
	attackMove(map, squad)
	return true
end

function squadAttack.processSquads(universe)
    local squads = universe.groupNumberToSquad
    local groupId = universe.squadIterator
    local squad
    if not groupId then
        groupId, squad = next(squads, groupId)
    else
        squad = squads[groupId]
        if not squad then
            groupId, squad = next(squads, nil)	-- the stored squad is gone: start over
        end
    end
    if not groupId then
        universe.squadIterator = nil
        -- next(squads, nil) already confirmed it is empty. Compact after use,
        -- not again on every idle tick.
        if squads ~= compactedSquads then
            compactedSquads = {}
            universe.groupNumberToSquad = compactedSquads
        end
    else
		compactedSquads = nil
		local map = squad.map
        local group = squad.group
        local following = next(squads, groupId)
        local goal=squad.goal or (not squad.flight and squad.localRaid and squad.localRaid.goal)
        local mission=goal and (goal.operation or goal.courier or goal.receipt or goal.relief or goal.recon)
        local order=squad.ordinaryOrder
        if (squad.watch or goal or squad.flightOrder or (order and (order.review or 0)<=game.tick))
            and map and map.surface.valid and universe.maps[map.surface.index]==map
            and group and group.valid and not squad.interrupted and squad.disbandTick>=game.tick then
            if squad.watch then intel.step(map,squad,game.tick) end
            if not squad.interrupted then
                if mission then
                    local threat=operations.maintain(map,squad,game.tick)
                    if threat then leaveSite(map,squad,game.tick,threat) end
                elseif goal and goal.commandAttempt then reviewMove(map,squad,goal,game.tick)
                elseif squad.flightOrder then aiBrain.flyers.review(map,squad,game.tick)
                elseif order and (order.review or 0)<=game.tick then
                    -- An ordinary move or a long ambush can lose its owner
                    -- even after the last look, without any casualty event.
                    order.review=game.tick+120
                    squadAttack.groundControl(squad)
                end
            end
        end
        if not map or not map.surface.valid or universe.maps[map.surface.index] ~= map then
			disbandSquad(universe, squads, groupId)
        elseif not (group and group.valid) then
			if squad.chunk and (squad.chunk ~= -1) then
				addDeathGenerator(map, squad.chunk, FIVE_DEATH_PHEROMONE_GENERATOR_AMOUNT)
			end	
			disbandSquad(universe, squads, groupId)
        elseif squad.interrupted or squad.disbandTick < game.tick then
            disbandSquad(universe, squads, groupId)
        elseif squad.pendingGather then
            squad.pendingGather = nil
            squadAttack.gather{group = group, tick = game.tick}
        elseif (group.state == defines.group_state.finished) then
            squadAttack.squadDispatch(map, squad)
		elseif squad.follows and squadAttack.leadChanged(map, squad) then
            squadAttack.squadDispatch(map, squad)
		elseif squad.flight and squad.strikeUntil and (squad.strikeUntil < game.tick) then
			-- hit and run: flights do not stay long on a target
			if aiBrain.flyers then
				aiBrain.flyers.onStrikeTimeout(map, squad)
			else
				squad.strikeUntil = nil
			end
		elseif not squad.checkTick then
			squad.checkTick = game.tick + 18000	
		elseif squad.checkTick < game.tick then	-- some groups get stuck. stuck + ignoring new commands!
			disbandSquad(universe, squads, groupId)
        end
        universe.squadIterator = following
    end
end

function squadAttack.squadDispatch(map, squad)
    if not squad or (squad.nextCommandTick and game.tick < squad.nextCommandTick) then return end
    local group = squad.group
    if task.owns(map, squad, group) then
        if (squad.learn or squad.flight) and (not group.is_script_driven or group.force.name~='enemy') then
            squad.disbandTick=game.tick
            return
        end
        if squad.interrupted then return end
        if squad.chunk and squad.chunk ~= -1 and not chunkQueue.isLive(map, squad.chunk) then
            removeSquadFromChunk(map, squad)
        end
		local members
		if not squad.detected then
			members = group.members
			if #members > 0 then
				squad.detected = isSquadDetected(group.surface, members[1])
			end
		end
		if squad.flight then
			if aiBrain.flyers then
				aiBrain.flyers.dispatch(map, squad, members)
			end
			return
		end
		-- A squad that lost all its units: no move planning for it, and a new command would make the engine delete the
		-- finished group at once. The member list is only read when the losses say that it may be empty.
		if (not members) and squad.startSize and ((squad.losses or 0) >= squad.startSize) then
			members = group.members
		end
		if members and (#members == 0) then
			squad.disbandTick = game.tick
			return
		end
        if squad.follows and squadAttack.follow(map, squad) then return end
        local status = squad.status
        if (status == SQUAD_RAIDING) then
            attackMove(map, squad)
        elseif (status == SQUAD_SETTLING) then
            settleMove(map, squad)
        elseif (status == SQUAD_RETREATING) then
            if squad.objectiveWithdrawal then
                squad.disbandTick = game.tick
                return
            end
			squad.compressed = true		-- some compressed units can join while retreating
            if squad.regroup and not squad.settlers and aiBrain.active(map.universe) and attackAllowed(map,game.tick)
                and field.modeCurrent(map,squad) and (squad.orderEpoch or 0)==(map.orderEpoch or 0) then
				squad.regroup = nil
				regroupSquad(map, squad)
				return
			end
            if squad.settlers then
                squad.status = SQUAD_SETTLING
                settleMove(map, squad)
            else
                squad.status = SQUAD_RAIDING
                attackMove(map, squad)
            end
        elseif (status == SQUAD_BUILDING) then
            removeSquadFromChunk(map, squad)
            buildMove(map, squad)
        elseif (status == SQUAD_GUARDING) then
            if squad.settlers then
                squad.status = SQUAD_SETTLING
                settleMove(map, squad)
            else
                squad.status = SQUAD_RAIDING
                attackMove(map, squad)
            end
        end
    end
end

squadAttackG = squadAttack
return squadAttack
