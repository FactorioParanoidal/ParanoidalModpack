if not mods["BetterBelts"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["BetterBelts_ultra-transport-belt"] = masked("FF40CB4A", "BetterBelts_ultra-class", "FF14CC14"),
})
