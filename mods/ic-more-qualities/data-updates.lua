-- Quality switched off: the mod adds nothing (see scripts/switches.lua).
local switches = require("scripts.switches")
if not switches.quality() then return end
if switches.defects() then require("prototypes.construction-unlocks")(data.raw, false) end

require("prototypes.utils")
require("prototypes.quality-base")
require("prototypes.qualities")
