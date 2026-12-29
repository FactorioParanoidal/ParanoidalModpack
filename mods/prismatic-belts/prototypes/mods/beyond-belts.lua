if not mods["beyond-belts"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["bb-hyper-belt"] = masked("FF2EE5D0", "bb-hyper-logistics"),
	["bb-extreme-belt"] = masked("FFFF7040", "bb-extreme-logistics"),
	["bb-ultimate-belt"] = masked("FFF04DFF", "bb-ultimate-logistics"),
})
