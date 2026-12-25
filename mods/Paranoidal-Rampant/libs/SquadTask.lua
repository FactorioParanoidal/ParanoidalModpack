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
    return not squad.closing and map.universe.groupNumberToSquad[squad.groupNumber] == squad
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
    return (heroes and heroes[id]) or (u.pendingRollbacks and (u.pendingRollbacks[id] or u.rollbackTargets[id]))
end

function task.recruit(map, squad, request)
    local id = squad.groupNumber
    if collecting[id] or map.universe.groupNumberToSquad[id] or request.command.group ~= squad.group
            or not live(map, squad, squad.group) then return 0 end
    collecting[id] = squad
    local found = map.surface.set_multi_command(request)
    collecting[id] = nil
    local group, u = squad.group, map.universe
    if not live(map, squad, group) or u.groupNumberToSquad[id] then return 0 end
    local heroes = u.champions and u.champions.units
    if found > 0 and ((heroes and next(heroes)) or u.pendingRollbacks) then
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
        map.points = map.points - cost
        if not extra then map.vengenceLimiter = math.max(0, map.vengenceLimiter - 2) end
    end
    return true
end

function task.beginGather(map, squad, group)
    if squad.onTheWay or squad.gathered or not task.owns(map, squad, group) then return false end
    -- Even an idle squad with no scent (and hence no onTheWay) has finished
    -- gathering. A later callback must not re-split, re-pack or re-dispatch it.
    squad.pendingGather, squad.gathered = nil, true
    return true
end

-- Serialise effects, not ticks: a recall and a retreat may both be correct.
-- Publish before the native call; an inner effect invalidates the outer
-- continuation. Never mistake set_command's lack of a return value for a loss.
function task.issue(map, squad, group, cmd, tick, goal, recall)
    if not task.owns(map, squad, group) or (goal and squad.goal ~= goal) then return end
    local attempt = (squad.commandAttempt or 0) + 1
    squad.commandAttempt, squad.onTheWay, squad.gathered = attempt, true, nil
    if goal and not squad.external then goal.commandAttempt = attempt end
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

-- Compound commands lose completed legs; identify the final attack, not a
-- particular remaining length. This check is needed only for a live order.
function task.flightOrder(sq,g)
    local group=sq.group
    if not group or not group.valid or not group.is_script_driven or group.force.name~='enemy'
        or (g.commandAttempt and g.commandAttempt~=sq.commandAttempt) then return false end
    local cmd=group.command
    if g.kind=='survey' then
        return cmd and cmd.type==defines.command.go_to_location and cmd.distraction==defines.distraction.by_damage
            and cmd.radius==8 and cmd.destination and cmd.destination.x==g.x and cmd.destination.y==g.y
    end
    if not cmd or cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
    local last=cmd.commands[#cmd.commands]
    if g.kind=='objective' then return task.attacking(last,g.entity) end
    return task.area(last,g.x,g.y,24,defines.distraction.by_anything)
end

-- The same signature gates recall, retreat and the evidence that can
-- release another group. A distraction is separate from group.command.
function task.groundOrder(sq,g,ownsMove)
    local group=sq.group
    if not (g.commandAttempt or (g.colonyRecord and (g.dispatched or g.issued)))
        or sq.commandAttempt~=g.commandAttempt or not group or not group.valid
        or not group.is_script_driven or group.force.name~='enemy' then return false end
    local cmd=group.command
    if not cmd then return false end
    if g.area then return task.area(cmd,g.x,g.y,18,defines.distraction.by_enemy) end
    if g.holding then return holding(cmd) end
    if not g.issued then return ownsMove and ownsMove(cmd,g) end
    if g.kind=='objective' then return task.attacking(cmd,g.entity) end
    -- Upgrade's one-tick wander can have already fallen off the compound.
    if cmd.type~=defines.command.compound or cmd.structure_type~=defines.compound_command.return_last then return false end
    local parts=cmd.commands
    if #parts~=1 and (#parts~=2 or parts[1].type~=defines.command.wander or parts[1].ticks_to_wait~=1) then return false end
    return task.area(parts[#parts],g.x,g.y,48,defines.distraction.by_anything)
end

function task.stopOwned(map,sq,g,tick,ownsMove)
    if not task.owns(map,sq,sq.group) or not task.groundOrder(sq,g,ownsMove) then return end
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
    return pack and pack.count or 1
end

return task
