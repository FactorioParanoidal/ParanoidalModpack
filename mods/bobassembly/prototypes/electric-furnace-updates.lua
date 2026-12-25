local K = require("prototypes.upgrade-kit")
if not (K.option("furnaces") and data.raw.furnace["electric-furnace"]) then return end
local first, second = "bob-electric-furnace-2", "bob-electric-furnace-3"
K.link("furnace", "electric-furnace", first)
K.link("furnace", first, second)
K.furnace(first, second, "advanced-material-processing-3", "advanced-material-processing-4")
