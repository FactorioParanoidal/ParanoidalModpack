-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
bio.family({ name = "angels-bio-butchery", type = "furnace", icon = "butchery", offset = 1, composite = true }, function(g, tint)
	g.working_visualisations = { bio.overlay(bio.mask(bio.stem("butchery"), tint, 160)) }
end)
