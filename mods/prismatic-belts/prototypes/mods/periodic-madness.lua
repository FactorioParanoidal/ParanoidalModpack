if not mods["periodic-madness"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")
local presets = api.defines.belt_presets

-- This progression replaces the Base adapter, not just its higher tiers.
api.transform_belts_and_related_connectables({
	["transport-belt"] = { preset = presets.standard, logistics_technology_name = "logistics" },
	["fast-transport-belt"] = masked("d1f36f37", "logistics-2", "ffff4000"),
	["pm-advanced-transport-belt"] = { preset = presets.fast, logistics_technology_name = "logistics-3" },
	["express-transport-belt"] = masked("ff33b4ff", "pm-logistics-4"),
	["pm-high-density-transport-belt"] = masked("d1d480ff", "pm-logistics-5", "ff7b4cd9"),
})
