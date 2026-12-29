-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.refining.entities) then
	return
end

local apply_skin = require("__reskins-angels__/prototypes/functions/machine-skins")

local tier_map = {
	["angels-washing-plant"] = { tier = 1 },
	["angels-washing-plant-2"] = { tier = 2 },

	-- Extended Angels
	["angels-washing-plant-3"] = { tier = 3 },
	["angels-washing-plant-4"] = { tier = 4 },
}

apply_skin({ group = "refining", name = "washing-plant", body = "washing-plant" }, tier_map)
