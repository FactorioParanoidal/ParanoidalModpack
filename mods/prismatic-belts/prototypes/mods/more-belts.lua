if not mods["more-belts"] then return end
local api = require("prototypes.api")
local argb = require("__reskins-sprite-utils__.colors").from_argb
local lane_icon = require("__prismatic-belts__.prototypes.lane-splitter-icon")
local palette = { "FF66FFBA", "FF669CFF", "FFFF9166", "FFC566FF", "FFFF66A6" }
for i, tint in ipairs(palette) do
	local level = i + 3
	local tier = "mk" .. level
	local name = "ddi-transport-belt-" .. tier
	api.transform_belt_and_related_connectables(name, {
		logistics_technology = { name = "logistics-" .. level },
		belt_animation_set = { mask_tint = argb(tint) },
	})
	lane_icon(name, "ddi-splitter-" .. tier, tier .. "-lane-splitter")
end

-- More Belts supplies the unprefixed lane splitter at final fixes.
for _, prefix in ipairs({ "fast-", "express-" }) do
	lane_icon(prefix .. "transport-belt", prefix .. "splitter", prefix .. "lane-splitter")
end
