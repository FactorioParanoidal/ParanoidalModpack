-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.bioprocessing.entities) then
	return
end

local apply_skin = require("__reskins-angels__/prototypes/functions/machine-skins")

local tier_map = {
	["angels-algae-farm"] = { tier = 1, prog_tier = 0 },
	["angels-algae-farm-2"] = { tier = 2, prog_tier = 1 },
	["angels-algae-farm-3"] = { tier = 3, prog_tier = 2 },
	["angels-algae-farm-4"] = { tier = 4, prog_tier = 3 },
	["angels-algae-farm-5"] = { tier = 5, prog_tier = 4 }, -- Extended Angels
}

apply_skin({ group = "bioprocessing", name = "algae-farm", speed = 0.4 }, tier_map)
