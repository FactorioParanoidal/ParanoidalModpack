-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local stem = bio.stem("composter")
bio.family({ name = "angels-composter", type = "furnace", icon = "composter" }, function(g, tint)
	if not (g.animation and g.animation.filename) then return end
	g.animation = util.copy(g.animation)
	g.animation.filename = stem .. "-body.png"
	g.working_visualisations = { bio.overlay(bio.mask(stem, tint, 160)) }
end)
