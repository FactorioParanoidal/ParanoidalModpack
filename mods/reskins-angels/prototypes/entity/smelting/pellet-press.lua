-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.smelting.entities) then
	return
end

local apply_skin = require("__reskins-angels__/prototypes/functions/machine-skins")

local tier_map = {
	["angels-pellet-press"] = { tier = 1, prog_tier = 3 },
	["angels-pellet-press-2"] = { tier = 2, prog_tier = 4 },
	["angels-pellet-press-3"] = { tier = 3, prog_tier = 5 },
	["angels-pellet-press-4"] = { tier = 4, prog_tier = 6 },
}

apply_skin({
	group = "smelting", name = "pellet-press", body = "pellet-press-base-baked",
	speed = 0.5, scale = 0.5, x = 0, y = 0, animated_mask = true,
	shadow = { width = 246, height = 132, columns = 6, x = 12, y = 17 },
}, tier_map)
