if not (mods["FactorioExtended-Plus-Transport"] or mods["FactorioExtended-Plus-Transport2"]) then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["rapid-transport-belt-mk1"] = masked("D12CD529", "logistics-4"),
	["rapid-transport-belt-mk2"] = masked("D19A2CC9", "logistics-5"),
})
