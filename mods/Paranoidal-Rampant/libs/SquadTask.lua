-- The existing squad IS the assignment. No shadow registry, second queue,
-- or second balance. A ticket may borrow its next goal, never the group.
local task = {}

local function live(map, squad, group)
    local surface = map.surface
    return squad.map == map and group and group.valid and group == squad.group
        and surface.valid and map.universe.maps[surface.index] == map and group.surface == surface
        and group.unique_id == squad.groupNumber
end

function task.owns(map, squad, group)
    -- Cleanup retains the ledger until its rotation. A detected handoff
    -- is final even if the native command later matches our signature again.
    return not squad.closing and not squad.interrupted and map.universe.groupNumberToSquad[squad.groupNumber] == squad
        and live(map, squad, group)
end

-- create_unit_group notifies listeners before returning. Do not recruit
-- into (or destroy) an object already used by someone in that callback.
-- This check is for NEW groups only, never for a saved or adopted one.
function task.create(map, position, force)
    local surface, u = map.surface, map.universe
    if not surface.valid or u.maps[surface.index] ~= map then return end
    local ok, group = pcall(surface.create_unit_group, {position = position, force = force})
    if not ok then
        -- 2.1.24 throws instead of returning a stale handle if a listener
        -- disbands the group. Do not mask an error raised by the listener.
        if group == 'UnitGroup creation failed for unknown reason.' then return end
        error(group, 0)
    end
    if group.valid and surface.valid and u.maps[surface.index] == map and group.surface == surface
            and not u.groupNumberToSquad[group.unique_id] and group.is_script_driven ~= false
            and not group.parent_group and not group.has_command and #group.members == 0 then
        return group
    end
end

-- Only populated on the native call stack, never between ticks. A callback
-- during recruitment is a fact, not permission to move an unpaid group.
local collecting = {}
function task.early(group)
    local squad = collecting[group.unique_id]
    if squad and squad.group == group then squad.pendingGather = true; return true end
end

-- A champion can be between private groups. A provisional replacement
-- awaiting rollback and its source must not be spent as separate units.
local function reserved(u, id, heroes)
    return (heroes and heroes[id]) or (u.pendingRollbacks and u.pendingRollbacks[id])
        or (u.rollbackTargets and u.rollbackTargets[id])
end
task.reserved=reserved

-- Units defending a nest or falling back finish that first.
local function busy(commandable)
    local cmd = commandable.command
    local kind = cmd and cmd.type
    return kind == defines.command.attack or kind == defines.command.attack_area
        or kind == defines.command.go_to_location
end

local function preferable(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if a.distance ~= b.distance then return a.distance < b.distance end
    return a.id < b.id
end

-- Calls the best suited free units first, up to two thirds of the squad: the
-- rest stays a natural mix. Same radius and total as the ordinary call, no
-- choice (and no order) when everyone around is needed anyway.
local SAMPLE = 300
local function callPreferred(map, squad, request, prefer)
    local group, u, want = squad.group, map.universe, request.unit_count
    local centre = group.position
    local found = map.surface.find_entities_filtered{position=centre, radius=request.unit_search_distance,
        force=group.force, type='unit', limit=SAMPLE}
    if #found <= want then return 0 end
    local heroes = u.champions and u.champions.units
    local picks, free = {}, 0
    for i = 1, #found do
        local unit = found[i]
        local commandable = unit.commandable
        if commandable and not commandable.parent_group and not reserved(u, unit.unit_number, heroes) then
            free = free + 1
            local score = prefer(unit.name)
            if score > 0 and not busy(commandable) then
                local p = unit.position
                picks[#picks+1] = {unit=unit, score=score, id=unit.unit_number,
                    distance=(p.x-centre.x)^2+(p.y-centre.y)^2}
            end
        end
    end
    if free <= want or #picks == 0 then return 0 end
    table.sort(picks, preferable)
    local taken = 0
    for i = 1, math.min(#picks, math.ceil(want*2/3)) do
        if not live(map, squad, group) then break end
        local unit = picks[i].unit
        local commandable = unit.valid and unit.commandable
        if commandable and not commandable.parent_group then
            commandable.set_command(request.command)
            -- Count the order, not the membership: should the engine admit the
            -- unit later, the squad must not outgrow the size it was paid for.
            taken = taken + 1
        end
    end
    return taken
end

-- prefer (optional): score of a unit name, see aiBrain.recruitTaste
function task.recruit(map, squad, request, prefer)
    local id = squad.groupNumber
    if collecting[id] or map.universe.groupNumberToSquad[id] or request.command.group ~= squad.group
            or not live(map, squad, squad.group) then return 0 end
    collecting[id] = squad
    local found = prefer and callPreferred(map, squad, request, prefer) or 0
    if found < request.unit_count and live(map, squad, squad.group) then
        request.unit_count = request.unit_count - found
        found = found + map.surface.set_multi_command(request)
    end
    collecting[id] = nil
    local group, u = squad.group, map.universe
    if not live(map, squad, group) or u.groupNumberToSquad[id] then return 0 end
    local heroes = u.champions and u.champions.units
    if found > 0 and ((heroes and next(heroes)) or u.pendingRollbacks or u.rollbackTargets) then
        -- set_multi_command has no per-unit exclusion. Reject a conflicting
        -- assignment before any debit or movement. Disband unlinks, not kills.
        for _, member in pairs(group.members) do
            if member.valid and reserved(u, member.unit_number, heroes) then
                group.destroy()
                return 0
            end
        end
    end
    return found -- a count, NOT a list of members that already arrived
end

-- Registration is common to formations with different payment rules. In
-- particular a builder mission is not a second paid attacking squad.
function task.register(map, squad)
    local groups, id = map.universe.groupNumberToSquad, squad.groupNumber
    if groups[id] or collecting[id] or not live(map, squad, squad.group) then return false end
    groups[id] = squad
    return true
end

-- No new points or limiter debit for external strikes or resurfacing
-- survivors (nil). A zero-price local formation still affects the limiter.
function task.accept(map, squad, cost, extra)
    if not task.register(map, squad) then return false end
    local u = map.universe
    u.squadCount = u.squadCount + 1
    if cost then
        -- Recruitment commands the members, not the group. Remember only
        -- a known empty command slot until the first dispatch or gathering.
        if squad.group.is_script_driven and not squad.group.has_command then squad.unordered=true end
        map.points = map.points - cost
        if not extra then map.vengenceLimiter = math.max(0, map.vengenceLimiter - 2) end
    end
    return true
end

function task.beginGather(map, squad, group)
    if squad.onTheWay or squad.gathered or not task.owns(map, squad, group) then return false end
    if squad.unordered and squad.learn and not squad.external and not squad.flight
        and (not group.is_script_driven or (group.has_command and group.state~=defines.group_state.finished)) then
        squad.interrupted=true
        return false
    end
    squad.unordered=nil
    -- Even an idle squad with no scent (and hence no onTheWay) has finished
    -- gathering. A later callback must not re-split, re-pack or re-dispatch it.
    squad.pendingGather, squad.gathered = nil, true
    return true
end

-- Scent moves, an ambush, a retreat and the one-tick recall have no
-- durable goal. Keep their scalar signature, not a reference to the shared
-- command template (its destination changes with the very next squad).
local function ordinary(u,sq,cmd)
    local r=sq.ordinaryOrder or {}
    r.review=nil
    if cmd==u.compoundMoveCommand or cmd==u.compoundAttackCommand then
        local last=cmd.commands[2]
        r.kind=cmd==u.compoundMoveCommand and 'move' or 'attack'
        r.moveX,r.moveY,r.moveDistraction=last.destination.x,last.destination.y,last.distraction
    elseif cmd==u.wonderCommand then
        r.kind,r.wait,r.radius='wander',cmd.ticks_to_wait,cmd.radius
    elseif cmd.type==defines.command.stop then
        r.kind,r.wait,r.distraction='stop',cmd.ticks_to_wait,cmd.distraction
    elseif cmd.type==defines.command.compound and cmd.commands[2] and cmd.commands[2].type==defines.command.stop then
        local p=cmd.commands[1].destination
        r.kind,r.wait,r.moveX,r.moveY='retreat',cmd.commands[2].ticks_to_wait,p.x,p.y
    else return end
    return r
end

-- Serialise effects, not ticks: a recall and a retreat may both be correct.
-- Publish before the native call; an inner effect invalidates the outer
-- continuation. Never mistake set_command's lack of a return value for a loss.
function task.issue(map, squad, group, cmd, tick, goal, recall)
    if not task.owns(map, squad, group) or (goal and squad.goal ~= goal) then return end
    local attempt = (squad.commandAttempt or 0) + 1
    squad.commandAttempt, squad.onTheWay, squad.gathered, squad.unordered = attempt, true, nil, nil
    if squad.learn and not squad.external and not squad.flight then
        squad.ordinaryOrder=not goal and ordinary(map.universe,squad,cmd) or nil
    end
    squad.idleUntil=nil
    if goal and not squad.external then
        goal.commandAttempt = attempt
        -- A callback can cancel the first command before beginRaid records
        -- its outcome. Publish its signature, not a premature issued flag.
        if goal.kind=='objective' then goal.targeting=cmd.type==defines.command.attack end
    end
    if recall then
        squad.nextCommandTick = tick + 1
    elseif tick then
        squad.nextCommandTick, squad.checkTick = tick + 60, tick + 18000
    end
    group.set_command(cmd)
    if squad.commandAttempt == attempt and (not goal or squad.goal == goal) and task.owns(map, squad, group) then
        return attempt
    end
end

function task.start(map, squad, group, attempt)
    if not attempt or squad.commandAttempt ~= attempt or not task.owns(map, squad, group) then return false end
    group.start_moving()
    return squad.commandAttempt == attempt and task.owns(map, squad, group)
end

local function holding(cmd)
    return cmd and cmd.type==defines.command.stop and cmd.ticks_to_wait==120 and cmd.distraction==defines.distraction.by_enemy
end

-- A waiting arm can have finished its short stop between rotation slots.
-- An unrelated live command, even at the right coordinates, is not a quorum.
function task.waiting(sq,g)
    return g.holding and sq.commandAttempt==g.commandAttempt
        and (sq.group.state==defines.group_state.finished or holding(sq.group.command))
end

function task.area(cmd,x,y,radius,distraction)
    return cmd and cmd.type==defines.command.attack_area and cmd.radius==radius and cmd.distraction==distraction
        and cmd.destination and cmd.destination.x==x and cmd.destination.y==y
end

function task.attacking(cmd,entity)
    return cmd and cmd.type==defines.command.attack and cmd.target==entity and cmd.distraction==defines.distraction.none
end

local function flightMove(cmd,x,y,radius,distraction)
    return cmd and cmd.type==defines.command.go_to_location and not cmd.destination_entity
        and cmd.distraction==distraction and cmd.radius==radius
        and cmd.destination and cmd.destination.x==x and cmd.destination.y==y
end

-- Compound commands lose completed legs. Check the surviving suffix; older
-- saves without the approach signature keep the final-attack check.
function task.flightOrder(sq,g,completed)
    local group=sq.group
    if sq.interrupted or not g or not group or not group.valid or not group.is_script_driven or group.force.name~='enemy'
        or (g.commandAttempt and g.commandAttempt~=sq.commandAttempt) then return false end
    -- Dispatch can accept completion of the same attempt. An event claiming
    -- new combat credit must still match the running command below.
    if completed and (group.state==defines.group_state.finished or (g.confirmed and not group.has_command)) then return true end
    local cmd=group.command
    if g.kind=='survey' or g.kind=='return' then
        local home=g.kind=='return'
        if g.viaX then
            if not cmd or cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
            local parts=cmd.commands
            if #parts~=1 and (#parts~=2 or not flightMove(parts[1],g.viaX,g.viaY,8,defines.distraction.none)) then return false end
            cmd=parts[#parts]
        end
        return flightMove(cmd,g.x,g.y,home and 16 or 8,home and defines.distraction.none or defines.distraction.by_damage)
    end
    if not cmd or cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
    local parts=cmd.commands
    local last=parts[#parts]
    if g.routed and #parts>1 then
        local i=#parts-1
        if not flightMove(parts[i],g.x,g.y,10,defines.distraction.by_damage) then return false end
        i=i-1
        if i>0 and g.seaX then
            if not flightMove(parts[i],g.seaX,g.seaY,12,defines.distraction.none) then return false end
            i=i-1
        end
        if i>0 and (i~=1 or not g.viaX or not flightMove(parts[i],g.viaX,g.viaY,8,defines.distraction.none)) then return false end
    end
    if g.kind=='objective' then return task.attacking(last,g.entity) end
    return task.area(last,g.x,g.y,24,defines.distraction.by_anything)
end

-- The same signature gates recall, retreat and the evidence that can
-- release another group. A distraction is separate from group.command.
function task.groundOrder(sq,g,ownsMove,observed)
    local group=sq.group
    if sq.interrupted or not (g.commandAttempt or (g.colonyRecord and (g.dispatched or g.issued)))
        or sq.commandAttempt~=g.commandAttempt or not group or not group.valid
        or not group.is_script_driven or group.force.name~='enemy' then return false end
    local cmd=observed or group.command
    if not cmd then return false end
    if g.area then return task.area(cmd,g.x,g.y,18,defines.distraction.by_enemy) end
    if g.holding then return holding(cmd) end
    if not g.issued and not g.targeting then return ownsMove and ownsMove(cmd,g) end
    if g.kind=='objective' then return task.attacking(cmd,g.entity) end
    -- Upgrade's one-tick wander can have already fallen off the compound.
    if cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
    local parts=cmd.commands
    if #parts~=1 and (#parts~=2 or parts[1].type~=defines.command.wander or parts[1].ticks_to_wait~=1) then return false end
    return task.area(parts[#parts],g.x,g.y,48,defines.distraction.by_anything)
end

-- No signature in an older save is not evidence that a command changed.
local function ordinaryOrder(sq,ownsMove)
    local r=sq.ordinaryOrder
    if not r then return true end
    local cmd=sq.group.command
    if not cmd then return false end
    if r.kind=='move' then return ownsMove(cmd,r) end
    if r.kind=='stop' then return cmd.type==defines.command.stop and cmd.ticks_to_wait==r.wait and cmd.distraction==r.distraction end
    if r.kind=='wander' then return cmd.type==defines.command.wander and cmd.radius==r.radius
        and cmd.ticks_to_wait==r.wait and not cmd.wander_in_group end
    if cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
    local parts=cmd.commands
    local first,last=parts[1],parts[#parts]
    if not last or #parts>2 then return false end
    if r.kind=='attack' then
        return (#parts==1 or (first.type==defines.command.wander and first.ticks_to_wait==1))
            and task.area(last,r.moveX,r.moveY,48,r.moveDistraction)
    end
    return last.type==defines.command.stop and last.ticks_to_wait==r.wait and last.distraction==defines.distraction.by_enemy
        and (#parts==1 or (first.type==defines.command.go_to_location and first.radius==6
            and first.distraction==defines.distraction.none and first.destination
            and first.destination.x==r.moveX and first.destination.y==r.moveY))
end

-- A ledger entry is not authority over a replacement command. Check before
-- crediting combat, redirecting survivors or destroying the native group.
function task.handedOff(sq,group,ownsMove)
    if not (sq.learn or sq.flight) or sq.external or not group or not group.valid then return false end
    if sq.interrupted or not group.is_script_driven or group.force.name~='enemy' then return true end
    if group.state==defines.group_state.finished or not group.has_command then return false end
    if sq.flightOrder then return not task.flightOrder(sq,sq.flightOrder) end
    local g=sq.goal or (sq.localRaid and sq.localRaid.goal)
    if g and g.commandAttempt then
        -- The loss handler may need the same command for the same event.
        -- Never cache this native snapshot across orders or callbacks.
        local observed=group.command
        return not task.groundOrder(sq,g,ownsMove,observed),observed
    end
    return not ordinaryOrder(sq,ownsMove)
end

function task.stopOwned(map,sq,g,tick,ownsMove)
    if not task.owns(map,sq,sq.group) then return end
    if not task.groundOrder(sq,g,ownsMove) then
        -- A recall can precede the rotating ownership check. Keep the
        -- handoff visible to disbanding even after the ticket is gone.
        if g.commandAttempt and g.commandAttempt==sq.commandAttempt and sq.group.has_command
            and sq.group.state~=defines.group_state.finished then sq.interrupted=true end
        return
    end
    -- A closed exact goal may remain until dispatch for withdrawal only.
    -- Its old attack must not shadow the one-tick stop's own signature.
    if sq.goal==g and g.done then g.commandAttempt=nil end
    return task.issue(map,sq,sq.group,{type=defines.command.stop,ticks_to_wait=1,
        distraction=defines.distraction.none},tick,nil,true)
end

-- add_member has no success result. Transfer only actual members and the
-- payload of the actual carrier, never a planned number of units.
function task.transfer(u, member, from, to)
    local cmd = member.valid and member.commandable
    if not cmd or cmd.parent_group ~= from or not to.valid or to == from
            or member.surface ~= to.surface or member.force ~= to.force then return 0 end
    if reserved(u, member.unit_number, u.champions and u.champions.units) then return 0 end
    to.add_member(member)
    cmd = member.valid and member.commandable
    if not cmd or cmd.parent_group ~= to or not to.valid then return 0 end
    local pack = u.compressedUnits[member.unit_number]
    -- A queued pack already follows its live carrier. Only an unqueued
    -- pack needs to wake the receiver's ordinary compression checks.
    return pack and pack.count or 1, pack and pack.count>1 and not pack.decompressing
end

return task
