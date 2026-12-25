-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local stem = bio.stem("field")

for _, field in ipairs({ "basic", "temperate", "swamp", "desert" }) do
	local basic = field == "basic"
	bio.family({
		name = "angels-" .. (basic and "crop" or field) .. "-farm", icon = "field",
		icon_base = "field-" .. field, offset = basic and 0 or 2,
	}, function(g, tint)
		local mask = bio.mask(stem, tint, 224)
		if basic then
			-- Only this body already includes soil and top surface (07B).
			local layers = g.animation and g.animation.layers
			if not (layers and layers[1]) then return end
			g.animation = util.copy(layers[1])
			g.animation.filename = stem .. "-basic-body.png"
			bio.append(g, bio.overlay(mask))
		else
			bio.append(g, bio.overlay(bio.sprite(stem .. "-overlay-baked", 224, 224, 0, "extra-high"), mask))
		end
	end)
end
