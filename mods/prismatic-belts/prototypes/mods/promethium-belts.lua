if not (mods["promethium-belts"] or mods["promethium-belts-rebalance"]) then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["promethium-transport-belt"] = masked("FFDD5FC1", "promethium-transport-belt", "FFFF1AF4"),
})
