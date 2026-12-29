if not mods["RandomFactorioThings"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["nuclear-transport-belt"] = masked("FF00FF00", "nuclear-logistics"),
	["plutonium-transport-belt"] = masked("DE00E1FF", "plutonium-logistics"),
})
