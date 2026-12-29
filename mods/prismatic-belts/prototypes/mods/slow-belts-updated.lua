if not mods["slow-belts-updated"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")

api.transform_belts_and_related_connectables({
	["slowest-belt"] = masked("FFDF8CBF"),
	["slower-belt"] = masked("FFDD9370"),
	["slow-belt"] = masked("FF6D77B9"),
})
