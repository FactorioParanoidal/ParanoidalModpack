-- Periodic Madness owns its own progression, including the first belt.
if mods["periodic-madness"] then return end
local defines = require("__prismatic-belts__.prototypes.defines")
local apply = require("__prismatic-belts__.prototypes.reskins")
local presets, speed = defines.belt_presets, defines.belt_sprites
apply("transport-belt", 1, "logistics", speed.standard, { preset = presets.standard })
apply("fast-transport-belt", 2, "logistics-2", speed.fast, { preset = presets.fast })
apply("express-transport-belt", 3, "logistics-3", speed.fast, { preset = presets.express })
