if not mods["AdvancedBeltsUpdated"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["elite-belt"] = masked("FF2DEB2D", "elite-logistics"),
	["extreme-belt"] = masked("FF2BFFE6", "extreme-logistics"),
	["supreme-belt"] = masked("FFF12BFF", "supreme-logistics"),
	["ultimate-belt"] = masked("FFFF7F4D", "ultimate-logistics"),
})
