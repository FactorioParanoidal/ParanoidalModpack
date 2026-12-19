-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local root = bio.trees .. "bio-generator-"
local body = "__reskins-compatibility__/graphics/entity/extendedangels/tree-generator/bio-generator-base"
local function layer(file) return bio.sprite(file, 160, 160, 0, "extra-high") end

-- The plant inside the common shell depends on climate, not machine tier.
for index, climate in ipairs({ "temperate", "swamp", "desert" }) do
	bio.family({ name = "angels-bio-generator-" .. climate, icon = "tree-generator-" .. climate, numbered = true }, function(g, tint)
		g.animation = { layers = {
			layer(root .. "shadow"), layer(body), bio.mask(bio.stem("tree-generator"), tint, 160),
			layer(root .. "pipes"), layer(root .. index), layer(root .. "top"),
		} }
		local glow = layer(root .. "top-on")
		glow.draw_as_glow = true
		g.working_visualisations = { {
			fadeout = true, animation = glow,
			light = { intensity = 4, size = 4, color = { r = 0.5, g = 1.0, b = 0.5 } },
		} }
	end)
end
