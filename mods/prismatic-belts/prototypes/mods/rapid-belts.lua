if not mods["rapid-belts-t4"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["rapid-transport-belt"] = masked("FFD1E595", "logistics-4"),
})
