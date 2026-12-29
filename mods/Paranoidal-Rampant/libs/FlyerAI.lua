-- Reforged Paranoidal: flights - flyer units acting on their own.
--
-- Flyers (startup setting rampantFixed--flyers) cross walls, water and cliffs. In the old behaviour they simply
-- walked with the ground squads. Here they form flights of their own:
--  * a ground attack squad that gathered flyers hands them over to a new flight;
--  * every few seconds a map may launch a flight from free flyers around an active nest, independently of the
--    ground waves (more often while a ground strike is under way, to hit somewhere else at the same time);
--  * a flight picks a weak spot of the player base (valuable, few turrets): shore targets are approached over the
--    water/void side, outposts and deep targets directly; target kinds are learned from outcomes;
--  * hit and run: after a short strike or heavy losses it moves to the next weak spot nearby or flies home.
-- Never before 10% evolution (flyers do not spawn earlier either, see SwarmUtils). Off in classic mode.

if flyerAIG then
    return flyerAIG
end
local flyerAI = {}
local task = require("SquadTask")

local constants = require("Constants")
local aiBrain = require("AIBrain")
local field = aiBrain.field
local intel, operations = aiBrain.intel, aiBrain.operations
local roles = require("FrontRoles")
local chatNames = require("ChatNames")
local aiPredicates = require("AIPredicates")
local unitGroupUtils = require("UnitGroupUtils")
local mapUtils = require("MapUtils")
local squadCompression = require("SquadCompression")
local unitUtils = require("UnitUtils")

local CHUNK_SIZE = constants.CHUNK_SIZE
local SQUAD_RAIDING = constants.SQUAD_RAIDING

local createSquad = unitGroupUtils.createSquad
local canAttack = aiPredicates.canAttack
local getChunkByXY = mapUtils.getChunkByXY
local getPathRating = require('ChunkPropertyUtils').getPathRating
local countPackedUnits = squadCompression.countPackedUnits
local championUnits = unitUtils.championUnits

local mRandom = math.random
local mFloor = math.floor
local mMax = math.max
local mMin = math.min

local DEFINES_DISTRACTION_NONE = defines.distraction.none
local DEFINES_DISTRACTION_BY_DAMAGE = defines.distraction.by_damage
local DEFINES_DISTRACTION_BY_ANYTHING = defines.distraction.by_anything

flyerAI.MIN_EVOLUTION = aiPredicates.FLYER_MIN_EVOLUTION
local MIN_FLIGHT_SIZE = 4
local MIN_SPLIT_SIZE = 3
local GATHER_RADIUS = 40
local GATHER_LIMIT = 30
local FLIGHT_COST = 20
local FLIGHT_RANGE = 40 * CHUNK_SIZE
local HOP_RANGE = 8 * CHUNK_SIZE
local MAX_HOPS = 2
local STRIKE_TICKS = 45 * 60        -- time on a target before moving on
local FLEE_LOSSES = 0.45
local FLYER_SPEED = 0.2             -- tiles per tick, for the travel time estimate

-- Character of a flight by the faction of its flyers (FrontRoles.wing): share of losses that sends it home, time on
-- a target, hops to further targets.
local WING = {
    flank = {flee = 0.3, stay = 25 * 60, hops = 3},
    web = {flee = 0.35, stay = 30 * 60, hops = 3},
    screen = {flee = 0.35},
    power = {flee = 0.45, stay = 60 * 60, hops = 1},
    guard = {flee = 0.65, stay = 70 * 60, hops = 1},
    hold = {flee = 0.55, stay = 60 * 60, hops = 1},
    rush = {flee = 0.6},
    breach = {flee = 0.8, stay = 60 * 60, hops = 1},
}
local POWER_TYPES = {"generator", "solar-panel", "accumulator", "boiler", "reactor", "fusion-generator"}
local COVERS_ASSAULT = {guard = true, hold = true, breach = true}

local function fleeShare(squad)
    local wing = WING[squad.flightRole or "line"]
    return wing and wing.flee or FLEE_LOSSES
end

local function taste(map, role, pick)
    local entry, c = pick.entry, pick.chunk
    if role == "power" then
        return map.surface.count_entities_filtered({area = {{c.x, c.y}, {c.x + 32, c.y + 32}}, type = POWER_TYPES,
            force = map.universe.activePlayerForces, limit = 1}) > 0 and 2.5 or 1
    elseif role == "flank" or role == "web" then
        return entry.turrets == 0 and 1.8 or 0.7
    elseif role == "rush" then
        return 1.5 / (1 + pick.distance / 320)
    elseif role == "screen" then
        return entry.shore and 1.5 or 1
    end
    return 1
end

aiBrain.flyers = flyerAI

----------------------------------------------------------------------------------------------------------------------
-- flyer prototypes (same on every peer; not stored)

local flyerNameList
local flyerNameSet
local function loadFlyerNames()
    flyerNameList = {}
    flyerNameSet = {}
    for name in pairs(prototypes.get_entity_filtered({{filter = "type", type = "unit"}})) do
        if aiPredicates.isRampantFlyer(name) then
            flyerNameList[#flyerNameList + 1] = name
            flyerNameSet[name] = true
        end
    end
end

local function flyersExist()
    if not flyerNameList then
        loadFlyerNames()
    end
    return #flyerNameList > 0
end

local function evolutionAllows(map)
    return aiPredicates.flyerEvolutionAllows(map.surface)
end

local function countFlights(universe, cap)
    local count = 0
    for _, squad in pairs(universe.groupNumberToSquad) do
        if squad.flight then
            count = count + 1
            if count==cap then break end -- neither caller needs the excess
        end
    end
    return count
end

local function flightCap(universe)
    return mMax(2, mFloor((universe.AI_MAX_SQUAD_COUNT or 20) * 0.25))
end

----------------------------------------------------------------------------------------------------------------------
-- targets

-- kinds: shore (approached from water/void), outpost (no turrets around), deep (most valuable weak spot)
local FLIGHT_KINDS = {"shore", "outpost", "deep"}
local kindNames = {}
local kindScores = {}

local function pickTarget(map, ai, x, y, range, excluded, tick, source, size, role)
    -- learned choice of the kind, then the best target of that kind
    local count = 0
    for i = 1, #FLIGHT_KINDS do
        local kind = FLIGHT_KINDS[i]
        local value, samples = aiBrain.valueOf(ai.flight, kind, tick)
        count = count + 1
        kindNames[count] = kind
        kindScores[count] = value + ((samples < 2) and 0.15 or 0)
    end
    local kind = aiBrain.softmaxPick(kindNames, kindScores, count, 0.15, 0.1)
    local escortX = ai.escortUntil > tick and ai.escortX or nil
    local preferred, preferredScore, backup, backupScore, preferredEscort, backupEscort
    local independent,independentScore
    local advice = source and operations.airAdvice(map,source,tick,size)
    for _, pick in ipairs(aiBrain.weakCandidates(map, x, y, range, excluded, true, tick)) do
        local entry, c = pick.entry, pick.chunk
        local score = pick.value / (1 + pick.distance / 640) * (0.7 + mRandom() * 0.6)
        local priority,escort=operations.airScore(advice,c,x,y)
        if priority > 0 then
            score=score*priority
            if not escort then score=score*taste(map,role,pick) end
            if not escort and escortX then
                local away = aiBrain.distance(c.x + 16, c.y + 16, escortX, ai.escortY)
                -- heavy flyers cover the ground assault, the others strike elsewhere
                if COVERS_ASSAULT[role] then score = score * mMax(0.4, 2 - away / 320)
                else score = score * mMin(2, 0.5 + away / 320) end
            end
            -- Disperse between comparable sites, but don't let a lone
            -- cheap alternative pull every follower off a major factory.
            if not escort and field.incoming(map,c,true,tick) then score=score*0.3 end
            if not escort and (not independentScore or score>independentScore) then independent,independentScore=entry,score end
            if not backupScore or score > backupScore then backup, backupScore, backupEscort = entry, score, escort end
            if (escort or kind == "deep" or (kind == "shore" and entry.shore) or (kind == "outpost" and entry.turrets == 0))
                    and (not preferredScore or score > preferredScore) then
                preferred, preferredScore, preferredEscort = entry, score, escort
            end
        end
    end
    -- A shoreline or an empty outpost is a preference, not an instruction
    -- to ignore a vastly more valuable safe target.
    if preferred and preferredScore*3>=backupScore then return preferred,preferredEscort and 'escort' or kind,preferredEscort,independent end
    return backup,backupEscort and 'escort' or 'deep',backupEscort,independent
end

-- Same shoreline proxy as isShore. Missing land is unknown, not guaranteed
-- water. Approach from our side instead of always flying around to north.
local function shoreApproach(map, chunk, goal, advice, range)
    local origin,guns=goal.origin,advice and advice.guns
    local bx,by,best,exposed,sx,sy,safe
    local direct=guns and aiBrain.distance(origin.x,origin.y,goal.x,goal.y)
    local limit=direct and mMin(range,direct*1.25,direct+120)
    for s = 1, 8 do
        local vector = aiBrain.SECTOR_VECTORS[s]
        local x = chunk.x + mFloor(vector[1] + 0.5) * CHUNK_SIZE
        local y = chunk.y + mFloor(vector[2] + 0.5) * CHUNK_SIZE
        local c = getChunkByXY(map, x, y)
        if c == -1 or getPathRating(map,c)<0.6 then
            local tx,ty=x+16,y+16
            local leg=aiBrain.distance(origin.x,origin.y,tx,ty)
            local turrets=c~=-1 and map.chunkToPlayerTurrets[c] or 0
            local cost=leg+aiBrain.distance(x,y,chunk.x,chunk.y)+(c==-1 and 12 or turrets*64)
            local clear=not guns or operations.airClear(guns,origin.x,origin.y,tx,ty,goal.x,goal.y)
            if not best or cost<best then bx,by,best,exposed=tx,ty,cost,not clear end
            -- A second shore can fit the hop where a dogleg to the first
            -- cannot. Don't buy that alternative with another known gun.
            if limit and clear and turrets==0 and (not safe or cost<safe)
                and leg+aiBrain.distance(tx,ty,goal.x,goal.y)<=limit then sx,sy,safe=tx,ty,cost end
        end
    end
    if exposed and safe then return sx,sy,true end
    return bx,by
end

----------------------------------------------------------------------------------------------------------------------
-- commands

local colonyAir = require("ColonyAir")
local function releaseObjective(map, squad, tick)
    local goal = squad.flightObjective
    if goal then
        field.closeObjective(map, goal, goal.confirmed, tick)
        squad.flightObjective = nil
    end
end

-- Freeze the loss count before charging any subsequent casualty. The
-- squad iterator unlinks our record without destroying a borrowed group.
local function relinquish(map,sq,order,tick)
    if sq.flightOrder~=order then return end
    local legs=sq.flightResults
    local leg=legs and legs[#legs]
    if leg and not leg.lastLoss then leg.lastLoss=sq.losses or 0 end
    sq.flightOrder,sq.strikeUntil,sq.interrupted=nil,nil,true
    sq.disbandTick,sq.nextCommandTick=tick,tick+1
    field.finishRaid(map,sq,'unconfirmed',tick)
    releaseObjective(map,sq,tick)
    if sq.watch then intel.finish(map,sq) end
end

local function stillOurs(map,sq,tick)
    local order=sq.flightOrder
    if sq.interrupted then return false end
    if not order or task.flightOrder(sq,order,true) then return true end
    relinquish(map,sq,order,tick)
    return false
end

-- A nested command superseding a native attempt is not a free retry.
local function superseded(map,sq,previous,tick)
    if previous==sq.commandAttempt then return false end
    if not sq.flightOrder then relinquish(map,sq,nil,tick) end
    return true
end

local function strike(map, squad, entry, kind, tick, escort)
    local group = squad.group
    if not task.owns(map,squad,group) or not field.modeCurrent(map,squad) or not evolutionAllows(map)
        or not aiPredicates.attackAllowed(map,tick) then return false end
    local advice
    if escort or (squad.watch and map.campaign and map.campaign.lessons[1]) then
        local source=intel.origin(map,squad)
        advice=source and operations.airAdvice(map,source,tick,mMax(1,squad.startSize-(squad.losses or 0)))
        local weight,confirmed=operations.airScore(advice,entry.chunk)
        if weight<=0 or (escort and confirmed~=escort) then return false end
    end
    local chunk = entry.chunk
    field.note(map, "air-selected", tick)
    local goal = aiBrain.raidGoal(map, entry, tick, true)
    goal.origin = group.position
    local objective = goal.kind == "objective" and goal or nil
    if not aiBrain.recheckRaid(map, goal) then
        if objective then field.closeObjective(map, objective, false, tick) end
        field.note(map, "unconfirmed", tick)
        return false
    end
    squad.flightObjective = objective
    local tx, ty = goal.x, goal.y
    local commands={}
    goal.routed=true
    local range=(squad.hops or 0)>0 and HOP_RANGE or FLIGHT_RANGE
    if kind=='shore' then
        goal.seaX,goal.seaY,goal.changedShore=shoreApproach(map,chunk,goal,advice,range)
        if not goal.seaX then kind='deep' end -- a direct leg must not train the shoreline tactic
    end
    if advice and advice.guns and not goal.changedShore then
        if goal.seaX then range=range-aiBrain.distance(goal.seaX,goal.seaY,tx,ty) end
        goal.viaX,goal.viaY=operations.airBypass(advice,goal.origin,goal.seaX or tx,goal.seaY or ty,range)
        if goal.viaX then
            commands[#commands+1]={type=defines.command.go_to_location,destination={x=goal.viaX,y=goal.viaY},
                radius=8,distraction=DEFINES_DISTRACTION_NONE}
        end
    end
    if goal.seaX then
        commands[#commands+1]={type=defines.command.go_to_location,destination={x=goal.seaX,y=goal.seaY},
            radius=12,distraction=DEFINES_DISTRACTION_NONE}
    end
    commands[#commands + 1] = {type = defines.command.go_to_location, destination = {x = tx, y = ty}, radius = 10,
                               distraction = DEFINES_DISTRACTION_BY_DAMAGE}
    if objective then
        commands[#commands + 1] = {type = defines.command.attack, target = objective.entity,
                                   distraction = DEFINES_DISTRACTION_NONE}
    else
        commands[#commands + 1] = {type = defines.command.attack_area, destination = {x = tx, y = ty}, radius = 24,
                                   distraction = DEFINES_DISTRACTION_BY_ANYTHING}
    end
    local previous=squad.commandAttempt
    local attempt = task.issue(map, squad, group, {type = defines.command.compound,
        structure_type = defines.compound_command.return_last, commands = commands}, tick)
    if not attempt then
        if objective and squad.flightObjective==objective then releaseObjective(map,squad,tick) end
        if not group.valid then squad.disbandTick=tick end
        return superseded(map,squad,previous,tick)
    end
    -- At most the initial strike + MAX_HOPS. A legacy flight already in
    -- progress keeps its single aggregate result until it lands.
    if not squad.flightKind or squad.flightResults then
        local legs = squad.flightResults or {}
        squad.flightResults = legs
        legs[#legs+1] = {kind=kind,lossBase=squad.losses or 0,assigned=objective~=nil,kills=0,credit=0,epoch=goal.epoch}
    end
    goal.commandAttempt,squad.flightOrder=attempt,goal
    squad.flightKind=squad.flightKind or kind
    field.beginRaid(map, squad, goal, tick)
    -- The attack was issued. A synchronous recall replaces its continuation,
    -- not the debit for launching it. Never read a destroyed group on return.
    if not task.start(map,squad,group,attempt) then relinquish(map,squad,goal,tick); return true end
    if not stillOurs(map,squad,tick) then return true end
    local position = group.position
    local travel = aiBrain.distance(position.x, position.y, tx, ty) / FLYER_SPEED
    squad.flightPhase = "strike"
    local linked=squad.watch and operations.airborne(map,squad,chunk,tick,escort)
    if escort and not linked then
        -- Access or the escort slot changed during issuance. The aircraft
        -- did fly to this area, but it did not coordinate with the lead.
        kind='deep'
        local legs=squad.flightResults
        if legs then
            legs[#legs].kind=kind
            if #legs==1 then squad.flightKind=kind end
        end
    end
    local wing = WING[squad.flightRole or "line"]
    squad.strikeUntil = tick + mFloor(travel) + (wing and wing.stay or STRIKE_TICKS)
    if objective then squad.strikeUntil = mMin(squad.strikeUntil, objective.untilTick)
    elseif map.universe.colonyMind then colonyAir.issued(map,squad,goal,tick) end
    squad.hitChunks[chunk] = true
    squad.nextCommandTick = tick + 60
    squad.checkTick = squad.strikeUntil + 18000
    aiBrain.debugPrint(map, "Авианалёт (бойцов: " .. tostring(squad.startSize) .. "), " .. chatNames.name(kind) .. ": удар [gps=" .. tx .. "," .. ty
        .. "," .. map.surface.name .. "]")
    return true
end

-- One native order and the original deadline, also on the way back.
-- A detour never turns reconnaissance into an attack or an extra hop.
local function transit(map,sq,p,tick,home)
    local order={kind=home and 'return' or 'survey',x=p.x,y=p.y,epoch=map.universe.frontRevision}
    local cmd={type=defines.command.go_to_location,destination=p,radius=home and 16 or 8,
        distraction=home and DEFINES_DISTRACTION_NONE or DEFINES_DISTRACTION_BY_DAMAGE}
    order.viaX,order.viaY=operations.transit(map,sq,p,tick,FLIGHT_RANGE)
    if order.viaX then
        cmd={type=defines.command.compound,structure_type=defines.compound_command.return_last,commands={
            {type=defines.command.go_to_location,destination={x=order.viaX,y=order.viaY},
                radius=8,distraction=DEFINES_DISTRACTION_NONE},cmd}}
    end
    order.commandAttempt=task.issue(map,sq,sq.group,cmd,tick)
    return order,order.commandAttempt
end

local function goHome(map, squad, tick)
    squad.flightOrder,squad.strikeUntil,squad.flightPhase=nil,nil,nil
    field.finishRaid(map, squad, "unconfirmed", tick)
    releaseObjective(map, squad, tick)
    local group,p,previous=squad.group,squad.originPosition,squad.commandAttempt
    local order,attempt=transit(map,squad,p,tick,true)
    if not attempt then
        if not superseded(map,squad,previous,tick) then squad.disbandTick=tick end
        return
    end
    squad.flightOrder,squad.flightPhase=order,'return'
    if not task.start(map,squad,group,attempt) then relinquish(map,squad,order,tick) end
end

local function relocateOrReturn(map, squad, tick)
    squad.flightOrder=nil
    -- A lock ends the mission, including when a different group destroys it.
    if squad.flightObjective or squad.returnAfterStrike or not field.modeCurrent(map, squad)
            or (squad.orderEpoch or 0) ~= (map.orderEpoch or 0)
            or not aiPredicates.attackAllowed(map, tick) or not evolutionAllows(map) then
        goHome(map, squad, tick)
        return
    end
    field.finishRaid(map, squad, "unconfirmed", tick)
    local ai = aiBrain.getMapAI(map)
    local losses = squad.losses or 0
    local wing = WING[squad.flightRole or "line"]
    if ((squad.hops or 0) < (wing and wing.hops or MAX_HOPS)) and (losses < squad.startSize * fleeShare(squad)) then
        local position = squad.group.position
        local entry, kind, escort = pickTarget(map, ai, position.x, position.y, HOP_RANGE, squad.hitChunks, tick,
            intel.origin(map,squad), squad.startSize-losses, squad.flightRole)
        if entry then
            squad.hops = (squad.hops or 0) + 1
            if strike(map, squad, entry, kind, tick, escort) then return end
        end
    end
    goHome(map, squad, tick)
end

----------------------------------------------------------------------------------------------------------------------
-- flights

local function registerFlight(map, group, size, tick)
    local universe = map.universe
    local squad = createSquad(group.position, map, group, false)
    squad.flight = true
    squad.doctrineEpoch, squad.orderEpoch = universe.doctrineEpoch, map.orderEpoch
    squad.excluded = true       -- not counted as an attack squad
    squad.status = SQUAD_RAIDING
    squad.startSize = size
    squad.losses = 0
    squad.kills = 0
    squad.hitChunks = {}
    squad.hops = 0
    squad.disbandTick = tick + 20 * 3600
    if task.register(map, squad) then return squad end
end

-- A reconnaissance flight crosses the coast and returns instead of
-- receiving an attack. It occupies the ordinary slot, timeout and payment.
local function survey(map,squad,point,seat,board,tick)
    local group,previous,w=squad.group,squad.commandAttempt,squad.watch
    local order,attempt=transit(map,squad,point,tick,false)
    if not attempt then return superseded(map,squad,previous,tick) end
    w.aim,w.survey,w.leg=point,true,tick
    squad.flightOrder=order
    seat.surveyAfter=tick+18000
    aiBrain.life.count(board,'surveys')
    squad.returnAfterStrike,squad.flightPhase=true,'strike'
    squad.strikeUntil=tick+600+mFloor(aiBrain.distance(group.position.x,group.position.y,point.x,point.y)/FLYER_SPEED)
    if not task.start(map,squad,group,attempt) then relinquish(map,squad,order,tick) end
    return true
end

-- first order of a new flight; false if there is nothing to strike (the flight is disbanded)
local function launch(map, squad, tick)
    local ai = aiBrain.getMapAI(map)
    local position = squad.group.position
    local entry, kind, escort = pickTarget(map, ai, position.x, position.y, FLIGHT_RANGE, nil, tick, intel.origin(map,squad), squad.startSize, squad.flightRole)
    if not entry then
        squad.disbandTick = tick
        return false
    end
    if not escort and not squad.flightPhase and squad.watch then
        local point,seat,board=operations.survey(map,squad,entry,tick)
        if point and aiPredicates.attackAllowed(map,tick) then
            if survey(map,squad,point,seat,board,tick) then return true end
            squad.disbandTick=tick
            return false
        end
    end
    if strike(map, squad, entry, kind, tick, escort) then return true end
    squad.disbandTick = tick
    return false
end

-- a ground attack squad hands its flyers over to a flight
function flyerAI.splitFlight(map, squad)
    local universe = map.universe
    if not flyersExist() or not evolutionAllows(map) then
        return
    end
    local cap=flightCap(universe)
    -- Don't fetch a potentially huge recursive members array at a full cap.
    -- Small paid assaults already have to classify their members when a slot
    -- is free; postpone the global count until they actually have a split.
    local small=squad.startSize and squad.startSize<=8
    if not small and countFlights(universe,cap)>=cap then return end
    local group = squad.group
    local members = group.members
    local champions = championUnits(universe)
    local flyers
    local count = 0
    for i = 1, #members do
        local member = members[i]
        if member.valid and flyerNameSet[member.name] and not task.reserved(universe,member.unit_number,champions)
            and member.commandable and member.commandable.parent_group==group then
            count = count + 1
            flyers = flyers or {}
            flyers[count] = member
        end
    end
    if count == 0 or (count < MIN_SPLIT_SIZE and count < #members) then return end
    if small and countFlights(universe,cap)>=cap then return end
    local tick = game.tick
    local ai = aiBrain.getMapAI(map)
    local origin = flyers[1].position
    local source = intel.origin(map,squad)
    local available = count + countPackedUnits(universe, flyers)
    local role = roles.wing(flyers)
    local entry,kind,escort,alternative=pickTarget(map,ai,origin.x,origin.y,FLIGHT_RANGE,nil,tick,source,available,role)
    if not entry or not aiPredicates.attackAllowed(map, tick) then return end
    if count == #members then
        local units = available
        if not squad.excluded then universe.squadCount = universe.squadCount - 1 end
        if squad.goal and squad.goal.kind == "objective" then
            aiBrain.field.closeObjective(map, squad.goal, false, tick)
        end
        if squad.waveId and aiBrain.heavy then aiBrain.heavy.onWaveSquadEnd(map,ai,squad) end
        field.releaseTarget(squad)
        squad.goal,squad.pendingGoal,squad.mutationSource,squad.waveId=nil,nil,nil,nil
        if squad.scoutRoute then squad.scoutRoute.ended=true; squad.scoutRoute=nil end
        if squad.feintPlan then squad.feintPlan.ended=true; squad.feintPlan=nil end
        if squad.colonySlot then field.colony.orders.dropped(map,squad,tick) end
        if squad.watch then intel.finish(map,squad) end
        squad.flight,squad.excluded,squad.ordinaryOrder=true,true,nil
        squad.flightRole=role
        -- Gathering losses are already absent from this roster.
        squad.startSize,squad.losses,squad.kills=units,0,0
        if source then intel.assign(map,squad,source,tick,true) end
        squad.hitChunks, squad.hops = {}, 0
        squad.originPosition = origin
        squad.disbandTick = tick + 20 * 3600
        if not strike(map,squad,entry,kind,tick,escort) then squad.disbandTick=tick end
        return
    end
    local flightGroup = task.create(map, origin, group.force)
    if not flightGroup then return end
    local units = 0
    if task.owns(map, squad, group) then
        for i = 1, count do
            units = units + task.transfer(universe, flyers[i], group, flightGroup)
        end
    end
    -- A failed admission leaves that flyer and its pack with the donor.
    if not flightGroup.valid then return end
    if units == 0 then
        if #flightGroup.members == 0 then flightGroup.destroy() end
        return
    end
    local flight = registerFlight(map, flightGroup, units, tick)
    if not flight then return end
    flight.flightRole=role
    if squad.startSize then
        squad.startSize = mMax(1, squad.startSize - units)
        if squad.watch then squad.watch.size=squad.startSize end
        if squad.scoutRoute then squad.scoutRoute.size=squad.startSize end
    end
    if source then intel.assign(map,flight,source,tick,true) end
    if escort and units~=available then
        -- Reuse the best independently screened candidate from the same
        -- draw. Do not send an undersized escort or reroll the shortlist.
        local advice=operations.airAdvice(map,source,tick,units)
        local weight,confirmed=operations.airScore(advice,entry.chunk)
        if confirmed~=escort then
            if weight<=0 then entry=alternative end
            if not entry or operations.airScore(advice,entry.chunk)<=0 then flight.disbandTick=tick;return end
            kind,escort='deep',nil
        end
    end
    if not strike(map,flight,entry,kind,tick,escort) then flight.disbandTick=tick end
end

local flyerQuery = {position = {0, 0}, radius = GATHER_RADIUS, force = "enemy", type = "unit", name = nil, limit = GATHER_LIMIT}

-- an active nest chunk to launch from: rotates over the active nests, then over the raid nests
local function nextLaunchChunk(map, ai)
    -- Three passes: the rest of this list, the other list, this list from its start.
    for _ = 1, 3 do
        local raid = ai.flightRaidTurn
        local chunks = raid and map.chunkToActiveRaidNest or map.chunkToActiveNest
        local slot = raid and "flightRaidNestKey" or "flightNestKey"
        local key = ai[slot]
        local chunk
        -- a stored chunk that left its table ends the list, next() would fail on it
        if not key or chunks[key] ~= nil then chunk = next(chunks, key) end
        ai[slot] = chunk
        if chunk then return chunk end
        ai.flightRaidTurn = not raid
    end
end

local function tryLaunch(map, tick)
    local universe = map.universe
    local ai = aiBrain.getMapAI(map)
    local due=ai.nextFlightTick
    ai.nextFlightTick = tick + 600
    if not due then return end -- no legacy due time: seed the normal clock, not a launch
    if (not map.frontTargets) or (map.points < FLIGHT_COST) or (not evolutionAllows(map)) or (not canAttack(map, tick)) then
        return
    end
    local chunk = nextLaunchChunk(map, ai)
    if not chunk or not aiBrain.chunkIsLive(map, chunk) or field.held(map, chunk, tick) then
        return
    end
    flyerQuery.position[1] = chunk.x + 16
    flyerQuery.position[2] = chunk.y + 16
    flyerQuery.name = flyerNameList
    local found = map.surface.find_entities_filtered(flyerQuery)
    local champions = championUnits(universe)
    local count = 0
    for i = 1, #found do
        local unit = found[i]
        local commandable = unit.commandable
        -- a flying champion walking home to regenerate has no group either
        if commandable and not commandable.parent_group and not task.reserved(universe,unit.unit_number,champions) then
            count = count + 1
            if count ~= i then found[count] = unit end
        end
    end
    if count < MIN_FLIGHT_SIZE then
        return
    end
    for i = #found, count + 1, -1 do found[i] = nil end
    if map.points < FLIGHT_COST + count + countPackedUnits(universe, found) then return end
    local group = task.create(map, found[1].position, found[1].force)
    if not group then return end
    -- A creation listener may already have taken a candidate. The admission
    -- minimum is physical, whereas the flight cost includes the actual packs.
    local joined, units = 0, 0
    for i = 1, count do
        local n = task.transfer(universe, found[i], nil, group)
        if n > 0 then joined, units = joined + 1, units + n end
    end
    if not group.valid then return end
    local cost = FLIGHT_COST + units
    if joined < MIN_FLIGHT_SIZE or map.points < cost or not evolutionAllows(map)
        or not aiPredicates.attackAllowed(map,tick) then group.destroy(); return end
    local flight = registerFlight(map, group, units, tick)
    if not flight then return end
    flight.flightRole = roles.wing(found)
    if universe.colonyOrders then intel.assign(map,flight,chunk,tick,true) end
    -- start_moving may notify a listener that recruits another paid squad.
    -- Commit the actual roster first; only an unissued flight gets it back.
    map.points = map.points - cost
    if launch(map, flight, tick) then
        field.launch(map, chunk, tick)
        ai.lastFlightTick = tick
        if universe.aiPointsPrintSpendingToChat then
            game.print(map.surface.name .. ": Очки: -" .. cost .. ". [Полёт] Всего: " .. string.format("%.2f", map.points))
        end
    else
        map.points = map.points + cost
    end
    -- the next flight: sooner when the AI is aggressive (temperament) or a ground strike is under way
    local delay = 2400 + mFloor(mRandom() * 3000 * (1.2 - (map.temperament or 0.5) * 0.6))
    if ai.escortUntil > tick then
        delay = mFloor(delay * 0.5)
    end
    ai.nextFlightTick = tick + delay
    return true -- a slot remains reserved even if the empty target list disbanded this flight
end

-- on_tick every 300 ticks
function flyerAI.plan(universe, tick)
    if not aiBrain.active(universe) or not flyersExist() then
        return
    end
    local slots
    for _, map in pairs(universe.maps) do
        if map and not map.suspended and map.surface and map.surface.valid and map.ai and (map.ai.nextFlightTick or 0)<=tick then
            if not slots then
                local cap=flightCap(universe)
                slots=cap-countFlights(universe,cap)
                if slots<=0 then return end
            end
            if tryLaunch(map,tick) then
                slots=slots-1
                if slots<=0 then return end
            end
        end
    end
end

-- group finished its command (target cleared, or arrived home)
function flyerAI.dispatch(map, squad, members)
    local tick = game.tick
    if squad.disbandTick and squad.disbandTick<=tick then return end -- failed split/launch on this very gathering callback
    if #(members or squad.group.members) == 0 then
        squad.disbandTick = tick     -- the whole flight was shot down: no new command for an empty group
        return
    end
    if not stillOurs(map,squad,tick) then return end
    local phase,w=squad.flightPhase,squad.watch
    if w and ((phase=='strike' and w.survey and not w.seen)
        or (phase=='return' and (w.packet or w.outcome or w.debrief))) then
        -- Dispatch and the sampler share the same six looks and witnesses.
        w.next,w.scanAfter=tick,nil
        intel.step(map,squad,tick)
    end
    if phase == "return" then
        if w and squad.watch==w and (w.packet or w.outcome or w.debrief)
            and intel.near(squad.group.position,squad.originPosition,80) then
            -- Never renew intelligence or launch a second sortie. Hold a
            -- completed group at home for at most one final relay window.
            w.homeUntil=w.homeUntil or mMin(tick+180,w.untilTick)
            if tick<w.homeUntil then
                local due=w.packet and w.arrival or tick+30
                squad.nextCommandTick=mMin(w.homeUntil,tick+30,mMax(tick+1,due))
                return
            end
        end
        squad.disbandTick = tick     -- home: the flyers idle at the nests again
    elseif phase == "strike" then
        relocateOrReturn(map, squad, tick)
    elseif field.modeCurrent(map, squad) and aiPredicates.attackAllowed(map, tick) and evolutionAllows(map) then
        launch(map, squad, tick)
    else
        squad.disbandTick = tick
    end
end

-- Review the assigned object in the existing rotation. A moved target
-- must not turn a recorded sighting into a live tracking beacon.
function flyerAI.review(map,squad,tick)
    local g=squad.flightOrder
    local current=g.epoch==map.universe.frontRevision and (squad.orderEpoch or 0)==(map.orderEpoch or 0)
    if g.review and tick<g.review and (current or not squad.strikeUntil) then return end
    g.review=tick+120
    if not stillOurs(map,squad,tick) or not squad.strikeUntil or squad.group.state==defines.group_state.finished then return end
    if current and (g.kind~='objective' or (not g.done and field.targetLive(map,g)))
        and (g.kind~='strike' or (aiBrain.chunkIsLive(map,g.targetChunk) and map.chunkToPlayerBase[g.targetChunk])) then return end
    squad.returnAfterStrike=true
    flyerAI.onStrikeTimeout(map,squad)
end

function flyerAI.onStrikeTimeout(map, squad)
    if not squad.strikeUntil then return end
    if squad.flightPhase == "strike" then
        local tick = game.tick
        if not stillOurs(map,squad,tick) then return end
        if not field.modeCurrent(map, squad) or not aiPredicates.attackAllowed(map, tick) or not evolutionAllows(map) then
            -- This timer can fire before the engine finishes its compound.
            -- Defer the return to dispatch; do not replace the running order.
            squad.strikeUntil, squad.returnAfterStrike = nil, true
        else
            relocateOrReturn(map, squad, tick)
        end
    else
        squad.strikeUntil = nil
    end
end

-- a flyer of the flight was killed by the player
function flyerAI.onLoss(map, squad, entity, tick, hostileLoss, position)
    local owned=stillOurs(map,squad,tick)
    squad.losses = (squad.losses or 0) + 1
    if not owned or squad.flightPhase~='strike' or not squad.strikeUntil then return end
    if not squad.engageX then
        position = position or entity.position
        squad.engageX = position.x
        squad.engageY = position.y
    end
    local abort=squad.losses>=squad.startSize*fleeShare(squad) and squad.group and squad.group.valid
    if hostileLoss then field.recordRaidLoss(map, squad, squad.startSize * fleeShare(squad), tick, position or entity.position) end
    if abort then
        aiBrain.debugPrint(map, "Авианалёт прекращает атаку; потери: " .. squad.losses .. "/" .. squad.startSize)
        goHome(map, squad, tick)
    end
end

function flyerAI.onFlightEnd(map, squad, tick)
    if aiBrain.active(map.universe) then releaseObjective(map, squad, tick) end
    if squad.learned or not squad.flightKind or (squad.orderEpoch or 0)~=(map.orderEpoch or 0) then
        return
    end
    squad.learned = true
    if squad.flightResults then
        local ai = aiBrain.getMapAI(map)
        for i, leg in ipairs(squad.flightResults) do
            local nextLeg = squad.flightResults[i+1]
            local losses = (leg.lastLoss or nextLeg and nextLeg.lossBase or squad.losses or 0) - leg.lossBase
            if not leg.interrupted and (not squad.interrupted or leg.lastLoss or nextLeg)
                and (not leg.epoch or leg.epoch==map.universe.frontRevision) and (losses>0 or leg.kills>0) then
                -- Transit/escape casualties cost the operation, even when they
                -- do not say anything about the defence of the target chunk.
                local size = mMax(1, squad.startSize - leg.lossBase)
                local reward = aiBrain.squadReward(leg.kills, losses, size, leg.credit, leg.objective, leg.assigned)
                aiBrain.updateValue(ai.flight, leg.kind, reward, tick)
                if map.universe.printAIStateChanges then
                    aiBrain.debugPrint(map, string.format("Цель авианалёта «%s»: уничтожено у цели %d, потеряно %d, результат %.2f",
                        chatNames.name(leg.kind), leg.kills, losses, reward))
                end
            end
        end
        return
    end
    -- A flight already in the air in an older save has no per-leg evidence.
    if squad.interrupted then return end
    local kills = squad.kills or 0
    local losses = squad.losses or 0
    if (kills == 0) and (losses == 0) then
        return
    end
    local reward = aiBrain.squadReward(kills, losses, mMax(1, squad.startSize or 1), squad.killCredit, squad.objectiveAchieved, squad.objectiveIssued)
    local ai = aiBrain.getMapAI(map)
    aiBrain.updateValue(ai.flight, squad.flightKind, reward, tick)
    aiBrain.debugPrint(map, string.format("Авианалёт «%s» завершён: уничтожено %d, потеряно %d, результат %.2f", chatNames.name(squad.flightKind), kills, losses, reward))
end

flyerAIG = flyerAI
return flyerAI
