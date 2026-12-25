-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local original = bio.trees .. "bio-arboretum-"
local base = "__reskins-compatibility__/graphics/entity/extendedangels/arboretum/bio-arboretum-base"
local function layer(file) return bio.sprite(file, 224, 256, -0.5) end

bio.family({ name = "angels-bio-arboretum", icon = "arboretum", numbered = true }, function(g, tint)
	g.animation = { layers = {
		layer(original .. "shadow"), layer(base), bio.mask(bio.stem("arboretum"), tint, 224, 256, -0.5),
		layer(original .. "pipes"), layer(original .. "off"),
	} }
end)
