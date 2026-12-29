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
	["angels-electro-whinning-cell"] = { tier = 1, prog_tier = 4 },
	["angels-electro-whinning-cell-2"] = { tier = 2, prog_tier = 5 },
	["angels-electro-whinning-cell-3"] = { tier = 3, prog_tier = 6 }, -- FIXME: This may no longer exist.
}

apply_skin({
	group = "refining", name = "electrowinning-cell", speed = 0.5,
	body = "electro-whinning-cell-baked", -- Historical filename; the mask uses the icon name.
}, tier_map)
