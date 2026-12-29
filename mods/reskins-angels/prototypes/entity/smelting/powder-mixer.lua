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
	["angels-powder-mixer"] = { tier = 1, prog_tier = 2 },
	["angels-powder-mixer-2"] = { tier = 2, prog_tier = 3 },
	["angels-powder-mixer-3"] = { tier = 3, prog_tier = 4 },
	["angels-powder-mixer-4"] = { tier = 4, prog_tier = 5 },
}

apply_skin({
	group = "smelting", name = "powder-mixer", speed = 0.5, scale = 0.5,
	x = 0.5, y = -9.5, animated_mask = true,
	shadow = { width = 183, height = 99, x = 13, y = 9 },
}, tier_map)
