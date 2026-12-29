-- Common defence of the nests. When a nest, a worm or an idle unit at a nest is killed, the free units around act
-- together instead of one by one:
--  * an attacker within reach is met by all of them at once;
--  * too many guns behind him: they fall back behind the nest and wait for the revenge squads;
--  * artillery or another gun from far away: they scatter.
-- Only units without a group: no recruitment, points or new units. One reaction per chunk in ten seconds and per
-- surface in one second.

local aiBrain = require("AIBrain")
local mapUtils = require("MapUtils")
local task = require("SquadTask")
local isForeign = require("ForeignEnemies").isForeign

local mRandom = math.random
local mSqrt = math.sqrt

local CHUNK_PAUSE = 600
local MAP_PAUSE = 60
local RETRY_PAUSE = 60      -- too few defenders: this chunk waits, but not for long
local SEARCH_PAUSE = 10     -- and the surface spreads its searches under a barrage
local CALL_RADIUS = 80
local BLAST_RADIUS = 40
local REACH = 75            -- an attacker farther away is not chased
local LIMIT = 60
local MIN_UNITS = 4

local query = {position = nil, radius = 0, force = "enemy", type = "unit", limit = LIMIT}

local function freeUnits(map, position, radius)
    local universe = map.universe
    local heroes = universe.champions and universe.champions.units
    query.position, query.radius = position, radius
    local found = map.surface.find_entities_filtered(query)
    local units = {}
    for i = 1, #found do
        local unit = found[i]
        local commandable = unit.valid and unit.commandable
        if commandable and (not commandable.parent_group) and not isForeign(unit.name)
            and not task.reserved(universe, unit.unit_number, heroes) then
            units[#units + 1] = unit
        end
    end
    return units
end

local function send(units, commandOf)
    for i = 1, #units do
        local unit = units[i]
        -- an earlier order can already have moved this unit into a group
        local commandable = unit.valid and unit.commandable
        if commandable and not commandable.parent_group then
            commandable.set_command(commandOf(unit))
        end
    end
end

local function walk(x, y)
    return {type = defines.command.go_to_location, destination = {x = x, y = y}, radius = 6,
            distraction = defines.distraction.by_damage}
end

function aiBrain.defend(map, chunk, position, cause, tick, blast)
    if chunk == -1 or not aiBrain.active(map.universe) or map.surface.peaceful_mode
        or tick < (chunk.defenceTick or 0) or tick < (map.defenceTick or 0) then
        return
    end
    local attacker
    if cause and cause.valid and cause.surface == map.surface then
        local hostile = map.universe.activePlayerForceSet
        if not (hostile and hostile[cause.force.name]) then
            return
        end
        attacker = cause.position
    end
    local dx, dy = 0, 0
    if attacker then
        dx, dy = attacker.x - position.x, attacker.y - position.y
    end
    local distance = mSqrt(dx * dx + dy * dy)
    if not attacker and not blast then
        return
    end
    local scatter = blast or distance > REACH
    local units = freeUnits(map, position, scatter and BLAST_RADIUS or CALL_RADIUS)
    if #units < (scatter and 1 or MIN_UNITS) then
        chunk.defenceTick, map.defenceTick = tick + RETRY_PAUSE, tick + SEARCH_PAUSE
        return
    end
    chunk.defenceTick, map.defenceTick = tick + CHUNK_PAUSE, tick + MAP_PAUSE

    if scatter then
        send(units, function(unit)
            local angle, far = mRandom() * 2 * math.pi, 28 + mRandom() * 24
            local from = unit.position
            return walk(from.x + math.cos(angle) * far, from.y + math.sin(angle) * far)
        end)
        return
    end

    local front = mapUtils.getChunkByPosition(map, attacker)
    local guns = front ~= -1 and aiBrain.turretsAround(map, front) or 0
    if guns > 0 then
        -- The same estimate as for the scouts and the assaults. A gun line longer than
        -- its sample is judged by the number of guns if that is more.
        local cover, full = aiBrain.intel.cover(map, attacker)
        guns = full and math.max(cover, guns) or cover
    end
    if guns * 3 > #units then
        local k = distance > 0 and 1 / distance or 0
        local x, y = position.x - dx * k * 44, position.y - dy * k * 44
        send(units, function()
            return walk(x + mRandom() * 24 - 12, y + mRandom() * 24 - 12)
        end)
        return
    end
    local order = {type = defines.command.attack_area, destination = {x = attacker.x, y = attacker.y}, radius = 20,
                   distraction = defines.distraction.by_enemy}
    send(units, function() return order end)
end

return aiBrain.defend
