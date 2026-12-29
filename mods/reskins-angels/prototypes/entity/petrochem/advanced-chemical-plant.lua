-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.petrochem.entities) then
	return
end

local apply_skin = require("__reskins-angels__/prototypes/functions/machine-skins")

local tier_map = {
	["angels-advanced-chemical-plant"] = { tier = 1, prog_tier = 2 },
	["angels-advanced-chemical-plant-2"] = { tier = 2, prog_tier = 4 },

	-- Extended Angels
	["angels-advanced-chemical-plant-3"] = { tier = 3, prog_tier = 5 },
}

apply_skin({ group = "petrochem", name = "advanced-chemical-plant", speed = 0.5 }, tier_map)
