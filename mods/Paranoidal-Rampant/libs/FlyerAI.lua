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

function flyerAI.isFlyer(name)
    if not flyerNameSet then
        loadFlyerNames()
    end
    return flyerNameSet[name] == true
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

local function pickTarget(map, ai, x, y, range, excluded, tick, source, size)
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
    local advice = source and operations.airAdvice(map,source,tick,size)
    for _, pick in ipairs(aiBrain.weakCandidates(map, x, y, range, excluded, true, tick)) do
        local entry, c = pick.entry, pick.chunk
        local score = pick.value / (1 + pick.distance / 640) * (0.7 + mRandom() * 0.6)
        local priority, escort = operations.airScore(advice,c)
        if priority > 0 then
            score=score*priority
            if not escort and escortX then
                local away = aiBrain.distance(c.x + 16, c.y + 16, escortX, ai.escortY)
                score = score * mMin(2, 0.5 + away / 320)
            end
            -- Disperse between comparable sites, but don't let a lone
            -- cheap alternative pull every follower off a major factory.
            if not escort and field.incoming(map,c,true,tick) then score=score*0.3 end
            if not backupScore or score > backupScore then backup, backupScore, backupEscort = entry, score, escort end
            if (escort or kind == "deep" or (kind == "shore" and entry.shore) or (kind == "outpost" and entry.turrets == 0))
                    and (not preferredScore or score > preferredScore) then
                preferred, preferredScore, preferredEscort = entry, score, escort
            end
        end
    end
    -- A shoreline or an empty outpost is a preference, not an instruction
    -- to ignore a vastly more valuable safe target.
    if preferred and preferredScore*3>=backupScore then return preferred, preferredEscort and 'escort' or kind, preferredEscort end
    return backup, backupEscort and 'escort' or 'deep', backupEscort
end

-- Same shoreline proxy as isShore. Missing land is unknown, not guaranteed
-- water. Approach from our side instead of always flying around to north.
local function shoreApproach(map, chunk, origin)
    local bx,by,best
    for s = 1, 8 do
        local vector = aiBrain.SECTOR_VECTORS[s]
        local x = chunk.x + mFloor(vector[1] + 0.5) * CHUNK_SIZE
        local y = chunk.y + mFloor(vector[2] + 0.5) * CHUNK_SIZE
        local c = getChunkByXY(map, x, y)
        if c == -1 or getPathRating(map,c)<0.6 then
            local tx,ty=x+16,y+16
            local cost=aiBrain.distance(origin.x,origin.y,tx,ty)+aiBrain.distance(x,y,chunk.x,chunk.y)
            cost=cost+(c==-1 and 12 or (map.chunkToPlayerTurrets[c] or 0)*64)
            if not best or cost<best then bx,by,best=tx,ty,cost end
        end
    end
    return bx,by
end

----------------------------------------------------------------------------------------------------------------------
-- commands

local colonyAir = require("ColonyAir")
local function strike(map, squad, entry, kind, tick, escort)
    local group = squad.group
    if not task.owns(map,squad,group) or not field.modeCurrent(map,squad) or not evolutionAllows(map)
        or not aiPredicates.attackAllowed(map,tick) then return false end
    if escort then
        local source=intel.origin(map,squad)
        local advice=source and operations.airAdvice(map,source,tick,mMax(1,squad.startSize-(squad.losses or 0)))
        local _,confirmed=operations.airScore(advice,entry.chunk)
        if confirmed~=escort then return false end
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
    local commands = {}
    if kind == "shore" then
        local wx, wy = shoreApproach(map, chunk, group.position)
        if wx then
            commands[#commands + 1] = {type = defines.command.go_to_location, destination = {x = wx, y = wy}, radius = 12,
                                       distraction = DEFINES_DISTRACTION_NONE}
        else
            kind = 'deep' -- a direct leg must not train the shoreline tactic
        end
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
    local attempt = task.issue(map, squad, group, {type = defines.command.compound,
        structure_type = defines.compound_command.return_last, commands = commands}, tick)
    if not attempt then
        if not group.valid then squad.disbandTick = tick end
        if objective then field.closeObjective(map, objective, false, tick) end
        return false
    end
    -- At most the initial strike + MAX_HOPS. A legacy flight already in
    -- progress keeps its single aggregate result until it lands.
    if not squad.flightKind or squad.flightResults then
        local legs = squad.flightResults or {}
        squad.flightResults = legs
        legs[#legs+1] = {kind = kind, lossBase = squad.losses or 0, assigned = objective ~= nil, kills = 0, credit = 0}
    end
    goal.commandAttempt,squad.flightOrder=attempt,goal
    field.beginRaid(map, squad, goal, tick)
    -- The attack was issued. A synchronous recall replaces its continuation,
    -- not the debit for launching it. Never read a destroyed group on return.
    if not task.start(map, squad, group, attempt) then return true end
    local position = group.position
    local travel = aiBrain.distance(position.x, position.y, tx, ty) / FLYER_SPEED
    squad.flightPhase = "strike"
    if squad.watch then operations.airborne(map,squad,chunk,tick,escort) end
    squad.flightKind = squad.flightKind or kind
    squad.strikeUntil = tick + mFloor(travel) + STRIKE_TICKS
    if objective then squad.strikeUntil = mMin(squad.strikeUntil, objective.untilTick)
    elseif map.universe.colonyMind then colonyAir.issued(map,squad,goal,tick) end
    squad.hitChunks[chunk] = true
    squad.nextCommandTick = tick + 60
    squad.checkTick = squad.strikeUntil + 18000
    aiBrain.debugPrint(map, "Авианалёт (бойцов: " .. tostring(squad.startSize) .. "), " .. chatNames.name(kind) .. ": удар [gps=" .. tx .. "," .. ty
        .. "," .. map.surface.name .. "]")
    return true
end

local function releaseObjective(map, squad, tick)
    local goal = squad.flightObjective
    if goal then
        field.closeObjective(map, goal, goal.confirmed, tick)
        squad.flightObjective = nil
        return true
    end
end

-- A timeout or the loss of a target is not authority over a replacement
-- order. Drop our claim and wait for an ordinary dispatch in that case.
local function stillOurs(map,squad,tick)
    local order=squad.flightOrder
    if not order or squad.group.state==defines.group_state.finished or task.flightOrder(squad,order) then return true end
    -- Losing the native target on a confirmed kill is not an interception.
    if order.confirmed and not squad.group.has_command then return true end
    squad.flightOrder,squad.strikeUntil,squad.returnAfterStrike,squad.interrupted=nil,nil,true,true
    local legs=squad.flightResults
    if legs and legs[#legs] then
        local leg=legs[#legs]
        if order.confirmed then leg.lastLoss=squad.losses or 0 else leg.interrupted=true end
    end
    field.finishRaid(map,squad,'unconfirmed',tick)
    releaseObjective(map,squad,tick)
    if squad.watch then intel.finish(map,squad) end
    return false
end

local function goHome(map, squad, tick)
    squad.flightOrder=nil
    field.finishRaid(map, squad, "unconfirmed", tick)
    releaseObjective(map, squad, tick)
    local group = squad.group
    squad.flightPhase = "return"
    squad.strikeUntil = nil
    local attempt = task.issue(map, squad, group, {type = defines.command.go_to_location,
        destination = {x = squad.originPosition.x, y = squad.originPosition.y},
        radius = 16, distraction = DEFINES_DISTRACTION_NONE}, tick)
    task.start(map, squad, group, attempt)
    if not group.valid then squad.disbandTick = tick end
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
    if ((squad.hops or 0) < MAX_HOPS) and (losses < squad.startSize * FLEE_LOSSES) then
        local position = squad.group.position
        local entry, kind, escort = pickTarget(map, ai, position.x, position.y, HOP_RANGE, squad.hitChunks, tick,
            intel.origin(map,squad), squad.startSize-losses)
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
    local group=squad.group
    local attempt=task.issue(map,squad,group,{type=defines.command.go_to_location,
        destination=point,radius=8,distraction=DEFINES_DISTRACTION_BY_DAMAGE},tick)
    if not attempt then return false end
    local w=squad.watch
    w.aim,w.survey,w.leg=point,true,tick
    squad.flightOrder={kind='survey',x=point.x,y=point.y,epoch=map.universe.frontRevision,commandAttempt=attempt}
    seat.surveyAfter=tick+18000
    aiBrain.life.count(board,'surveys')
    squad.returnAfterStrike,squad.flightPhase=true,'strike'
    squad.strikeUntil=tick+600+mFloor(aiBrain.distance(group.position.x,group.position.y,point.x,point.y)/FLYER_SPEED)
    task.start(map,squad,group,attempt)
    return true
end

-- first order of a new flight; false if there is nothing to strike (the flight is disbanded)
local function launch(map, squad, tick)
    local ai = aiBrain.getMapAI(map)
    local position = squad.group.position
    local entry, kind, escort = pickTarget(map, ai, position.x, position.y, FLIGHT_RANGE, nil, tick, intel.origin(map,squad), squad.startSize)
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
        if member.valid and flyerNameSet[member.name] and not (champions and champions[member.unit_number]) then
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
    local entry, kind, escort = pickTarget(map, ai, origin.x, origin.y, FLIGHT_RANGE, nil, tick, source, available)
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
        squad.flight, squad.excluded = true, true
        squad.startSize = units
        squad.watch = nil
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
    if squad.startSize then
        squad.startSize = mMax(1, squad.startSize - units)
        if squad.watch then squad.watch.size=squad.startSize end
        if squad.scoutRoute then squad.scoutRoute.size=squad.startSize end
    end
    if source then intel.assign(map,flight,source,tick,true) end
    if not strike(map,flight,entry,kind,tick,escort) then flight.disbandTick=tick end
end

local flyerQuery = {position = {0, 0}, radius = GATHER_RADIUS, force = "enemy", type = "unit", name = nil, limit = GATHER_LIMIT}

-- an active nest chunk to launch from: rotates over the active nests, then over the raid nests
local function rotate(chunks, key)
    if key and (chunks[key] == nil) then
        key = nil       -- the stored chunk left the table: start over
    end
    local chunk = next(chunks, key)
    if (not chunk) and key then
        chunk = next(chunks, nil)
    end
    return chunk
end

local function nextLaunchChunk(map, ai)
    local chunk = rotate(map.chunkToActiveNest, ai.flightNestKey)
    if chunk then
        ai.flightNestKey = chunk
        return chunk
    end
    chunk = rotate(map.chunkToActiveRaidNest, ai.flightRaidNestKey)
    ai.flightRaidNestKey = chunk
    return chunk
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
        if commandable and (not commandable.parent_group) and not (champions and champions[unit.unit_number]) then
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
    if joined < MIN_FLIGHT_SIZE or map.points < cost then group.destroy(); return end
    local flight = registerFlight(map, group, units, tick)
    if not flight then return end
    if universe.colonyOrders then intel.assign(map,flight,chunk,tick,true) end
    if launch(map, flight, tick) then
        field.launch(map, chunk, tick)
        ai.lastFlightTick = tick
        map.points = map.points - cost
        if universe.aiPointsPrintSpendingToChat then
            game.print(map.surface.name .. ": Очки: -" .. cost .. ". [Полёт] Всего: " .. string.format("%.2f", map.points))
        end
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
    if #(members or squad.group.members) == 0 then
        squad.disbandTick = tick     -- the whole flight was shot down: no new command for an empty group
        return
    end
    local phase = squad.flightPhase
    local w=squad.watch
    if w and w.survey and ((phase=='strike' and not w.seen) or (phase=='return' and w.packet)) then
        -- A native flight can reach the shore or its nest between two
        -- rotation slots. Use the same scan allowance before turning home.
        w.next,w.scanAfter=tick,nil
        intel.step(map,squad,tick)
    end
    if phase == "return" then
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
    if (g.review and tick<g.review) or not squad.strikeUntil or squad.group.state==defines.group_state.finished then return end
    g.review=tick+120
    if not stillOurs(map,squad,tick) then return end
    if g.epoch==map.universe.frontRevision and (squad.orderEpoch or 0)==(map.orderEpoch or 0)
        and (g.kind~='objective' or (not g.done and field.targetLive(map,g)))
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
    squad.losses = (squad.losses or 0) + 1
    if not squad.engageX then
        position = position or entity.position
        squad.engageX = position.x
        squad.engageY = position.y
    end
    local abort=squad.flightPhase=='strike' and squad.losses>=squad.startSize*FLEE_LOSSES
        and squad.group and squad.group.valid
    if abort and (not squad.strikeUntil or not stillOurs(map,squad,tick)) then return end
    if hostileLoss then field.recordRaidLoss(map, squad, squad.startSize * FLEE_LOSSES, tick, position or entity.position) end
    if abort then
        aiBrain.debugPrint(map, "Авианалёт прекращает атаку; потери: " .. squad.losses .. "/" .. squad.startSize)
        goHome(map, squad, tick)
    end
end

function flyerAI.onFlightEnd(map, squad, tick)
    if aiBrain.active(map.universe) then releaseObjective(map, squad, tick) end
    if squad.learned or not squad.flightKind then
        return
    end
    squad.learned = true
    if squad.flightResults then
        local ai = aiBrain.getMapAI(map)
        for i, leg in ipairs(squad.flightResults) do
            local nextLeg = squad.flightResults[i+1]
            local losses = (leg.lastLoss or nextLeg and nextLeg.lossBase or squad.losses or 0) - leg.lossBase
            if not leg.interrupted and (losses>0 or leg.kills>0) then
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
