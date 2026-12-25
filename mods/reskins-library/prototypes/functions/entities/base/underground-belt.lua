-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

local setup = require("__reskins-library__.prototypes.functions.entities.base.belt-common")
local util = require("util")
local prefix = "__reskins-library__/graphics/entity/base/underground-belt/underground-belt-structure-"
local patch = "__base__/graphics/entity/express-underground-belt/express-underground-belt-structure-"

local function sheet(filename, y)
	return { filename = filename .. ".png", priority = "extra-high", width = 192, height = 192, y = y, scale = 0.5 }
end

local function opening(tint, y)
	local mask = sheet(prefix .. "mask", y)
	mask.blend_mode, mask.tint = "additive", util.copy(tint)
	return { sheets = { sheet(prefix .. "baked", y), mask } }
end

function reskins.lib.apply_skin.underground_belt(name, tier, tint, make_tier_labels, reskin_vanilla_entity)
	local entity, color = setup("underground-belt", name, tier, tint, make_tier_labels, reskin_vanilla_entity)
	if not entity then return end
	-- The side exit is baked differently: its mask uses normal blending.
	local side_mask = sheet(prefix .. "side-out-mask-baked")
	side_mask.tint = util.copy(color)
	entity.structure = {
		direction_in = opening(color, 192), direction_out = opening(color),
		direction_in_side_loading = opening(color, 3 * 192),
		direction_out_side_loading = { sheets = { sheet(prefix .. "side-out-base"), side_mask } },
		back_patch = { sheet = sheet(patch .. "back-patch") },
		front_patch = { sheet = sheet(patch .. "front-patch") },
	}
end
