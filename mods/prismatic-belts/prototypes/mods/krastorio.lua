if not (mods["Krastorio2"] or mods["Krastorio2-spaced-out"]) then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["kr-advanced-transport-belt"] = masked("d13ade21", "kr-logistic-4"),
	["kr-superior-transport-belt"] = masked("d1a30bd6", "kr-logistic-5"),
})
