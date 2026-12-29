if not mods["AdvancedBeltsSA"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["extreme-belt"] = masked("FF2BFFE6", "extreme-logistics"),
	["ultimate-belt"] = masked("FFFF7F4D", "ultimate-logistics"),
	["high-speed-belt"] = masked("FFF12BFF", "high-speed-logistics"),
})
