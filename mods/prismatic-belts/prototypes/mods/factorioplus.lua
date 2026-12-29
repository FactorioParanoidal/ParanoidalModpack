if not mods["factorioplus"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["basic-transport-belt"] = masked("D17D7D7D", "logistics-basic"),
	["turbo-transport-belt"] = masked("FF8AE58A", "logistics-4"),
	["supersonic-transport-belt"] = masked("FFCC8BE4", "logistics-5"),
})
