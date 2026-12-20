local config = {}

-- imported

local mathUtils = require("legacy/libs/MathUtils")

-- imported functions

local gaussianRandomRange = mathUtils.gaussianRandomRange
local mCeil = math.ceil


-- configurations

-- Validate saved overrides as well as new remote calls. A mean may be fractional,
-- but a request for a specific number of group members must be integral.
function config.waveSizeValue(value)
    if type(value) == "number" and value >= 1 and value <= 1000 then return value end
end

function config.getAttackWaveMaxSize(universe)
    local overrides = universe.allowExternalControl and universe.externalControlValues
    return (overrides and config.waveSizeValue(overrides.attackWaveMaxSize)) or universe.attackWaveMaxSize
end

function config.getAttackWaveSize(map)
    local universe = map.universe
    local overrides = universe.allowExternalControl and universe.externalControlValues
    return (overrides and (config.waveSizeValue(map.externalWaveSize) or config.waveSizeValue(overrides.attackWaveSize))) or map.attackWaveSize
end

--[[
    attackWaveScaling is used to calculate the attack wave size from the evolutionFactor
    default is universe.attackWaveMaxSize * (evolutionFactor ^ 1.666667)
    DOES NOT affect vanilla biters waves
--]]
config.attackWaveScaling = function (map)
    local universe = map.universe
    return mCeil(gaussianRandomRange(config.getAttackWaveSize(map),
                                     map.attackWaveDeviation,
                                     1,
                                     map.attackWaveUpperBound))
end

config.settlerWaveScaling = function (map)
    local universe = map.universe
    return mCeil(gaussianRandomRange(map.settlerWaveSize,
                                     map.settlerWaveDeviation,
                                     universe.expansionMinSize,
                                     universe.expansionMaxSize))
end

return config
