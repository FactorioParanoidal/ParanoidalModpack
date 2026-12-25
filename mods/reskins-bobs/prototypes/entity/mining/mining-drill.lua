-- Copyright (c) 2024 Kirazy. Part of Artisanal Reskins: Bob's Mods. See LICENSE.md.
if mods["classic-mining-drill"] or mods["semi-classic-mining-drill"] then return end
if not (reskins.bobs and reskins.bobs.triggers.mining.entities) then return end

local paint = require("__reskins-bobs__.prototypes.functions.drill-graphics")
local side_window = { { 22, 14, 0, -52 }, { 22, 14, 0, -52 }, { 24, 14, 0, -52 } }
paint({
	root = "__reskins-bobs__/graphics/entity/mining/mining-drill/",
	machine = "__base__/graphics/entity/electric-mining-drill/",
	-- Rectangles are { width, height, x, y }. The front tip uses the full side shadow.
	vertical = { 162, 156, 1, -11 }, horizontal = { 80, 160, 2, -12 }, tip = { 66, 154, -3, 3 },
	shadow = { 218, 56, 21, 5 }, side_shadow = { 180, 164, 48, 5 },
	output = {
		north = { 60, 66, -3, -44 }, east = { 50, 74, 30, -8 }, south = { 84, 56, -1, 34 }, west = { 50, 60, -31, -13 },
	},
	smoke = {
		north = { 42, 58, -1, -44 }, east = { 46, 56, 24, -12 }, south = { 48, 36, -2, 20 }, west = { 46, 54, -25, -11 },
	},
	-- Body, shadow, optional front. Fixed bodies use base art even for area drills.
	dry = {
		north = { { 190, 208, 0, -4 }, { 212, 204, 6, -3 } },
		east = { { 192, 188, 0, -4 }, { 222, 182, 10, 2 }, { 136, 148, 21, 10 } },
		south = { { 184, 192, 0, -1 }, { 212, 204, 6, 2 }, { 190, 104, 0, 27 }, fixed = true },
		west = { { 192, 188, 0, -4 }, { 200, 182, -5, 2 }, { 134, 140, -22, 12 } },
	},
	wet = {
		north = { { 190, 198, 0, -7 }, { 248, 222, 12, 1 }, { 200, 130, 0, 16 } },
		east = { { 194, 208, -2, -9 }, { 226, 202, 9, 5 }, { 208, 148, 3, 11 } },
		south = { { 192, 208, 1, -5 }, { 248, 192, 12, 5 }, { 192, 140, 0, 18 }, fixed = true },
		west = { { 194, 208, 1, -9 }, { 260, 202, 9, 6 }, { 208, 144, -4, 12 }, fixed = true },
	},
	-- Window, fluid base, flow. North has no bottom window.
	bottom = {
		east = side_window, west = side_window,
		south = { { 30, 20, -2, -43 }, { 28, 18, -2, -43 }, { 26, 16, -2, -42 } },
	},
	front = {
		north = { { 172, 90, 0, 9 }, { 178, 94, 0, 9 }, { 172, 88, 0, 10 } },
		east = { { 82, 110, -15, 9 }, { 82, 106, -15, 10 }, { 78, 106, -14, 10 }, foreground = true },
		south = { { 172, 22, 0, -7 }, { 178, 28, 0, -7 }, { 172, 22, 0, -8 }, foreground = true },
		west = { { 80, 106, 14, 10 }, { 80, 102, 14, 11 }, { 78, 102, 14, 11 }, foreground = true },
	},
})
