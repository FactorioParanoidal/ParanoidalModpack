if angelsmods.refining and not angelsmods.ores.disable_ore_override then return end
local deposits = require("prototypes.generation.ore-pairs")
deposits.external({"y-res1", "y-res2"}, deposits.iron)
