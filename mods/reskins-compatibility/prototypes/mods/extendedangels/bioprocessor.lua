-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local bio = require("__reskins-compatibility__.prototypes.functions.bio-machines")
local stem = bio.stem("bioprocessor")
local transparent = "__angelsbioprocessinggraphics__/graphics/entity/bio-processor/bio-processor-trans.png"

bio.family({ name = "angels-bio-processor", icon = "bioprocessor" }, function(g, tint)
	-- Other integrations can insert recipe-tinted layers before this one.
	local visuals = g.working_visualisations or {}
	for i, visual in ipairs(visuals) do
		local animation = visual.animation
		if visual.always_draw and animation and animation.filename == transparent then
			local owned = util.copy(visual)
			owned.animation.filename = stem .. "-trans-baked.png"
			visuals[i] = owned
			bio.append(g, bio.overlay(bio.animated(bio.mask(stem, tint, 224), 0.5)))
			break
		end
	end
end)
