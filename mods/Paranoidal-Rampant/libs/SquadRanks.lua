-- Two echelons of a large assault: the melee units stay in the paid squad, the spitters follow it in a group of their
-- own (squadAttack.follow) and join the fight once the first echelon has met the enemy. The same units at the same
-- price: the second group takes no squad slot and learns nothing itself, its kills count for the first.

local aiBrain = require("AIBrain")
local task = require("SquadTask")
local unitGroupUtils = require("UnitGroupUtils")

local MIN_FRONT = 8
local MIN_REAR = 5
local SPLIT_GOALS = {strike = true, approach = true, objective = true}

-- returns the new second squad, nil if the squad stays whole
function aiBrain.echelon(map, squad, tick)
    local goal, universe = squad.goal, map.universe
    if not squad.learn or squad.flight or squad.support or squad.settlers or squad.external or squad.kamikaze
        or squad.rabid or squad.waveId or squad.hasSpiders or squad.undergoundAttack or squad.fieldBreach
        or squad.colonySlot or squad.colonyMission or squad.campaignAssigned or squad.onTheWay or squad.compressed
        or (squad.startSize or 0) < MIN_FRONT + MIN_REAR
        or universe.squadCount > (universe.AI_MAX_SQUAD_COUNT or 20) * 0.8 then
        return
    end
    if goal and (not SPLIT_GOALS[goal.kind] or goal.operation or goal.courier or goal.receipt or goal.relief
        or goal.recon or goal.colonyRecord) then
        return
    end
    local group = squad.group
    local members = group.members
    local rear, front = {}, 0
    for i = 1, #members do
        local unit = members[i]
        if unit.valid and unit.type == "unit" then
            if unit.name:find("spitter", 1, true) then
                rear[#rear + 1] = unit
            else
                front = front + 1
            end
        end
    end
    if front < MIN_FRONT or #rear < MIN_REAR then
        return
    end
    local place = group.position
    local second = task.create(map, place, group.force)
    if not second then
        return
    end
    local moved, packed = 0, false
    if task.owns(map, squad, group) then
        for i = 1, #rear do
            local units, pack = task.transfer(universe, rear[i], group, second)
            moved, packed = moved + units, packed or pack
        end
    end
    if not second.valid then
        return
    end
    if moved == 0 then
        if #second.members == 0 then
            second.destroy()
        end
        return
    end
    -- From here on the units belong to the second group whatever happens to its record.
    squad.startSize = math.max(1, squad.startSize - moved)
    if squad.watch then
        squad.watch.size = squad.startSize
    end
    local follower = unitGroupUtils.createSquad(place, map, second, false)
    if not follower or not task.register(map, follower) then
        if second.valid and not universe.groupNumberToSquad[second.unique_id] then
            second.destroy()        -- unlinks the units, does not kill them
        end
        return
    end
    follower.excluded = true
    follower.follows, follower.rearOf = squad.groupNumber, squad.groupNumber
    follower.doctrineEpoch, follower.orderEpoch = universe.doctrineEpoch, map.orderEpoch
    follower.heavyEpoch = universe.heavyEpoch
    follower.tactic, follower.noise, follower.retreatAt = "assault", squad.noise, 0.5
    follower.startSize, follower.losses, follower.kills = moved, 0, 0
    follower.originX, follower.originY = squad.originX, squad.originY
    squad.rearSize = moved      -- the lesson of the first echelon covers both groups
    follower.compressed = packed or nil
    follower.disbandTick = tick + 72000
    return follower
end

return aiBrain.echelon
