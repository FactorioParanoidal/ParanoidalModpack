if unitGroupUtilsG then
    return unitGroupUtilsG
end
local unitGroupUtils = {}

-- imports

local mapUtils = require("legacy/libs/MapUtils")
local constants = require("legacy/libs/Constants")
local chunkPropertyUtils = require("legacy/libs/ChunkPropertyUtils")
require("legacy/config")

-- constants

local SQUAD_RETREATING = constants.SQUAD_RETREATING
local SQUAD_GUARDING = constants.SQUAD_GUARDING

-- imported functions

local getSquadsOnChunk = chunkPropertyUtils.getSquadsOnChunk

local getNeighborChunks = mapUtils.getNeighborChunks

-- module code

function unitGroupUtils.findNearbyRetreatingSquad(map, chunk)

    for _,squad in pairs(getSquadsOnChunk(map, chunk)) do
        local unitGroup = squad.group
        if (squad.status == SQUAD_RETREATING) and unitGroup and unitGroup.valid then
            return squad
        end
    end

    local neighbors = getNeighborChunks(map, chunk.x, chunk.y)

    for i=1,#neighbors do
        local neighbor = neighbors[i]
        if neighbor ~= -1 then
            for _,squad in pairs(getSquadsOnChunk(map, neighbor)) do
                local unitGroup = squad.group
                if (squad.status == SQUAD_RETREATING) and unitGroup and unitGroup.valid then
                    return squad
                end
            end
        end
    end
    return nil
end

function unitGroupUtils.findNearbySquad(map, chunk)

    for _,squad in pairs(getSquadsOnChunk(map, chunk)) do
        local unitGroup = squad.group
        if unitGroup and unitGroup.valid then
            return squad
        end
    end

    local neighbors = getNeighborChunks(map, chunk.x, chunk.y)

    for i=1,#neighbors do
        local neighbor = neighbors[i]
        if neighbor ~= -1 then
            for _,squad in pairs(getSquadsOnChunk(map, neighbor)) do
                local unitGroup = squad.group
                if unitGroup and unitGroup.valid then
                    return squad
                end
            end
        end
    end

    return nil
end

-- A creation listener can disband or adopt the group before the native
-- call returns. Only a fresh, empty group is ours to recruit into.
function unitGroupUtils.tryCreate(map, position, force)
    local surface, u = map.surface, map.universe
    if not surface.valid or u.maps[surface.index] ~= map then return end
    local ok, group = pcall(surface.create_unit_group, {position=position, force=force})
    if not ok then
        if group == 'UnitGroup creation failed for unknown reason.' then return end
        error(group, 0)
    end
    if group.valid and surface.valid and u.maps[surface.index] == map and group.surface == surface
        and not u.groupNumberToSquad[group.unique_id] and group.is_script_driven ~= false
        and not group.parent_group and not group.has_command and #group.members == 0 then return group end
end

-- add_member has no success result. Preserve the actual owner, including
-- an idle champion, and count only packs whose carriers really joined.
function unitGroupUtils.transfer(u, member, from, to)
    local cmd = member.valid and member.commandable
    if not cmd or cmd.parent_group ~= from or not to.valid or to == from
        or member.surface ~= to.surface or member.force ~= to.force
        or (u.champions and u.champions.units and u.champions.units[member.unit_number]) then return 0 end
    to.add_member(member)
    cmd = member.valid and member.commandable
    if not cmd or cmd.parent_group ~= to or not to.valid then return 0 end
    local pack = u.compressedUnits[member.unit_number]
    return pack and pack.count or 1, pack and pack.count > 1 and not pack.decompressing
end

function unitGroupUtils.createSquad(position, map, group, settlers)
    local unitGroup = group or map.surface.create_unit_group({position=position})

    local squad = {
        group = unitGroup,
        status = SQUAD_GUARDING,
        rabid = false,
        penalties = {},
        base = nil,
        frenzy = false,
        map = map,
        disbandTick = game.tick + 144000,
        settlers = settlers or false,
        siege = false,
        kamikaze = false,
        vengence = false,
        frenzyPosition = {x = 0,
                          y = 0},
        maxDistance = 0,
        groupNumber = unitGroup.unique_id,
        originPosition = {x = 0,
                          y = 0},
        prevChunk = -1,
        undergoundAttack = nil,	-- if true then it will be converted to underground attack when finish gathering
        nextCommandTick = nil, -- if number and lesser than game.tick then skip squad processing
        chunk = -1,
        excluded = nil	-- if true, then universe.builderCount or universe.squadCount will not reduce when squad disbanded
    }

    if position then
        squad.originPosition.x = position.x
        squad.originPosition.y = position.y
    elseif group then
        squad.originPosition.x = group.position.x
        squad.originPosition.y = group.position.y
    end

    return squad
end

unitGroupUtilsG = unitGroupUtils
return unitGroupUtils
