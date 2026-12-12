if (unitUtilsG) then
    return unitUtilsG
end
local unitUtils = {}

-- imports

local constants = require("Constants")

-- constants

local ENERGY_THIEF_DRAIN_CRYSTALS = constants.ENERGY_THIEF_DRAIN_CRYSTALS

-- imported functions

-- module code

function unitUtils.convertTypeToDrainCrystal(evolutionFactor, entity)
    if (entity == "pole") then
        return "crystal-drain-pole-rampant"
    else
        if (entity == "smallUnit") then
            if (evolutionFactor < 0.25) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[1]
            elseif (evolutionFactor < 0.50) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[2]
            elseif (evolutionFactor < 0.75) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[3]
            else
                return ENERGY_THIEF_DRAIN_CRYSTALS[4]
            end
        elseif (entity == "unit") then
            if (evolutionFactor < 0.25) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[4]
            elseif (evolutionFactor < 0.50) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[5]
            elseif (evolutionFactor < 0.75) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[6]
            else
                return ENERGY_THIEF_DRAIN_CRYSTALS[7]
            end
        else
            if (evolutionFactor < 0.25) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[7]
            elseif (evolutionFactor < 0.50) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[8]
            elseif (evolutionFactor < 0.75) then
                return ENERGY_THIEF_DRAIN_CRYSTALS[9]
            else
                return ENERGY_THIEF_DRAIN_CRYSTALS[10]
            end
        end
    end
end

-- Paranoidal: units of the tracked champions and hour bosses (libs/Champions.lua) by unit number, nil when there are
-- none. Scripts that destroy, replace, pack, buff or regroup units skip these: a champion lost that way vanishes
-- without its loot. Callers look up entity.unit_number only when the table is not nil.
function unitUtils.championUnits(universe)
    local data = universe and universe.champions
    local units = data and data.units
    if units and (next(units) ~= nil) then
        return units
    end
    return nil
end

-- A rejected rollback is still our responsibility after a squad disbands.
-- Only retry removal of the exact provisional enemy, never a site or its neighbours.
function unitUtils.rollbackReplacement(universe, source, provisional)
    if not provisional.valid or provisional.destroy() then return end
    -- All participants are units, spawners or turrets. Key by the save's
    -- stable entity numbers, not by the Lua wrappers returned by each query.
    local targetId = provisional.unit_number
    universe.pendingRollbacks = universe.pendingRollbacks or {}
    universe.pendingRollbacks[source.unit_number] = {entity = provisional, targetId = targetId}
    universe.rollbackTargets = universe.rollbackTargets or {}
    universe.rollbackTargets[targetId] = true
end

-- Neither side may be packed or converted again while cleanup is outstanding.
function unitUtils.replacementBlocked(universe, entity)
    if not universe.pendingRollbacks then return false end
    if not entity.valid then return true end
    local id = entity.unit_number
    return universe.pendingRollbacks[id] ~= nil or universe.rollbackTargets[id] == true
end

function unitUtils.retryRollback(universe)
    local pending = universe.pendingRollbacks
    if not pending then return end
    local source = universe.rollbackCursor
    if not (source and pending[source]) then source = next(pending) end
    if not source then
        universe.pendingRollbacks, universe.rollbackTargets, universe.rollbackCursor = nil, nil, nil
        return
    end
    universe.rollbackCursor = next(pending, source)
    local job = pending[source]
    local entity = job.entity
    if not entity.valid or entity.force.name ~= "enemy" or entity.destroy() then
        pending[source] = nil
        universe.rollbackTargets[job.targetId] = nil
        if not next(pending) then
            universe.pendingRollbacks, universe.rollbackTargets, universe.rollbackCursor = nil, nil, nil
        end
    end
end

unitUtilsG = unitUtils
return unitUtils
