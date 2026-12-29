if not mods["quantum-belts"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["quantum-belt"] = masked("FFD92EE5", "quantum-logistics"),
})
