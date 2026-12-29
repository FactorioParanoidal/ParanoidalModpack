if not mods["Belts_Pro"] then return end
local api = require("prototypes.api")
local masked = require("__prismatic-belts__.prototypes.masked-belt")
local argb = require("__reskins-sprite-utils__.colors").from_argb

local ultra = masked("FFCC3380", "ultrasuperior-belts", "FFFF0080")
ultra.belt_animation_set.arrow_tint = argb("FFFD0071")
api.transform_belts_and_related_connectables({
	["advanced-transport-belt"] = masked("FF62E856"),
	["superior-transport-belt"] = masked("FFDE66FF", "superior-belts", "FFAA00CC"),
	["ultrasuperior-transport-belt"] = ultra,
})
