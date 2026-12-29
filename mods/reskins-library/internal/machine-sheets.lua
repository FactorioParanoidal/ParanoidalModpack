-- Frame width, height, count, columns; optional motion rectangle in pixels.
-- These are lookup keys, not a dependency on either optional skin pack.
-- Each consumer decides which sheets to split, and at which stage.
local centrifuge = "__reskins-bobs__/graphics/entity/assembly/centrifuge/"
local engine = "__reskins-bobs__/graphics/entity/power/steam-engine/"
local extended = "__reskins-compatibility__/graphics/entity/extendedangels/"

return {
	bobs = {
		[centrifuge .. "base-2.0/centrifuge-C.png"] = { 237, 214, 64, 8, 49, 0, 109, 140 },
		[centrifuge .. "centrifuge-B-baked.png"] = { 156, 234, 64, 8, 38, 1, 82, 169 },
		[centrifuge .. "centrifuge-A-baked.png"] = { 139, 246, 64, 8 },
		[engine .. "steam-engine-H-baked.png"] = { 352, 257, 32, 8, 68, 0, 221, 236 },
		[engine .. "steam-engine-V-baked.png"] = { 225, 391, 32, 8, 2, 1, 182, 265 },
	},
	compatibility = {
		[extended .. "nutrient-extractor/nutrient-extractor-baked.png"] = { 160, 160, 25, 5, 36, 34, 89, 86 },
		[extended .. "press/press-baked.png"] = { 160, 160, 25, 5, 54, 61, 51, 15 },
		[extended .. "seed-extractor/seed-extractor-baked.png"] = { 160, 160, 25, 5, 35, 6, 118, 76 },
	},
}
