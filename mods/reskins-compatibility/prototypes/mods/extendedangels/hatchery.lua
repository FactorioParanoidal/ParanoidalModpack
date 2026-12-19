-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local stem = bio.stem("hatchery")
local function layer(suffix)
	return bio.sprite(stem .. suffix, 160, 160, 0, "extra-high")
end

bio.family({ name = "angels-bio-hatchery", type = "furnace", icon = "hatchery", offset = 2 }, function(g, tint)
	g.idle_animation = nil
	g.animation = { layers = { layer("-idle-baked"), bio.mask(stem .. "-idle", tint, 160) } }
	local shadow = bio.sprite(stem .. "-shadow", 160)
	shadow.draw_as_shadow = true
	local light = bio.animated(layer("-working-light"), 0.35)
	light.draw_as_light = true
	g.working_visualisations = {
		{ animation = { layers = {
			bio.animated(layer("-working-baked"), 0.35),
			bio.animated(bio.mask(stem .. "-working", tint, 160), 0.35),
		} } },
		{ always_draw = true, animation = shadow },
		{ fadeout = true, animation = light },
	}
end)
