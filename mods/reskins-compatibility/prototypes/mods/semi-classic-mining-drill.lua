-- Copyright (c) 2024 Kirazy. Part of Artisanal Reskins: Compatibility. See LICENSE.md.
if not (mods["semi-classic-mining-drill"] and reskins.bobs and reskins.bobs.triggers.mining.entities) then return end
local paint = require("__reskins-bobs__.prototypes.functions.drill-graphics")
paint({
	semi = true,
	root = "__reskins-compatibility__/graphics/entity/semi-classic-mining-drill/electric-mining-drill/",
	machine = "__semi-classic-mining-drill__/graphics/entity/electric-mining-drill/",
	vertical = { 194, 154, 0, -21 }, horizontal = { 104, 178, -3, -27 }, tip = { 54, 136, 14, -23 },
	shadow = { 232, 50, 49, 7 }, side_shadow = { 236, 138, 48, 5 },
	output = {
		north = { 72, 66, -1, -44 }, east = { 50, 56, 30, -11 }, south = { 82, 56, -1, 34 }, west = { 50, 56, -31, -12 },
	},
	smoke = {
		north = { 46, 58, 1, -44 }, east = { 52, 56, 25, -12 }, south = { 48, 36, -2, 20 }, west = { 46, 54, -25, -11 },
	},
	-- Body, shadow, front: the horizontal drill tip moves in front of this frame.
	dry = {
		north = { { 194, 242, 0, -12 }, { 274, 206, 19, -3 } },
		east = { { 194, 94, 0, -33 }, { 276, 170, 20, 6 }, { 208, 186, 3, 2 } },
		south = { { 194, 240, 0, -7 }, { 274, 204, 19, 2 }, { 172, 42, 0, 13 } },
		west = { { 194, 94, 0, -33 }, { 282, 170, 15, 6 }, { 210, 190, -4, 1 } },
	},
	wet = {
		north = { { 194, 242, 0, -12 }, { 276, 222, 19, 1 }, { 162, 124, -2, 20 } },
		east = { { 194, 94, 0, -33 }, { 276, 194, 20, 8 }, { 208, 186, 3, 2 }, fixed = true },
		south = { { 194, 240, 0, -7 }, { 276, 204, 19, 2 }, { 192, 70, 0, 19 } },
		west = { { 194, 94, 0, -33 }, { 284, 194, 15, 8 }, { 210, 190, -4, 1 } },
	},
	-- Unlike Bob's drill the north background with the -front suffix goes underneath.
	bottom = {
		north = { { 132, 28, -1, -18 }, { 130, 36, 0, -17 }, { 130, 28, -2, -17 }, foreground = true },
		south = { { 132, 88, -1, -33 }, { 130, 96, 0, -32 }, { 130, 88, -2, -32 } },
	},
	front = {
		north = { { 30, 20, 1, 21 }, { 28, 22, 2, 21 }, { 26, 20, 2, 22 } },
		east = { { 86, 86, -12, 0 }, { 82, 88, -12, -1 }, { 82, 86, -12, 0 }, foreground = true },
		west = { { 88, 86, 11, 0 }, { 82, 88, 12, -1 }, { 84, 86, 11, 0 }, foreground = true },
	},
})
