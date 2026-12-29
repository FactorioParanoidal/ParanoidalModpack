if unitGroupUtilsG then
    return unitGroupUtilsG
end
local unitGroupUtils = {}
local task = require("SquadTask")

-- imports

local constants = require("Constants")
require("__Paranoidal-Rampant__/config")

-- constants

local SQUAD_GUARDING = constants.SQUAD_GUARDING

-- module code

function unitGroupUtils.createSquad(position, map, group, settlers)
    local unitGroup = group or task.create(map, position)
    if not unitGroup or not unitGroup.valid then return end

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
