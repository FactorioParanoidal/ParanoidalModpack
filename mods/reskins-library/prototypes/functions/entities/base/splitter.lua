-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

local setup = require("__reskins-library__.prototypes.functions.entities.base.belt-common")
local util = require("util")
local root = "__reskins-library__/graphics/entity/base/splitter/"

local function section(direction, tint, width, height, x, y, patch)
	local path = root .. direction .. "/splitter-" .. direction .. (patch and "-top_patch-" or "-")
	local function layer(suffix)
		return {
			filename = path .. suffix .. ".png", frame_count = 32, line_length = 8,
			priority = "extra-high", width = width, height = height,
			shift = util.by_pixel(x, y), scale = 0.5,
		}
	end
	local mask = layer("mask")
	mask.blend_mode, mask.tint = "additive", util.copy(tint)
	return { layers = { layer("baked"), mask } }
end

function reskins.lib.apply_skin.splitter(name, tier, tint, make_tier_labels, reskin_vanilla_entity)
	local entity, color = setup("splitter", name, tier, tint, make_tier_labels, reskin_vanilla_entity)
	if not entity then return end
	entity.structure = {
		north = section("north", color, 160, 70, 7, 0),
		east = section("east", color, 90, 84, 4, 13),
		south = section("south", color, 164, 64, 4, 0),
		west = section("west", color, 94, 86, 5, 12),
	}
	entity.structure_patch = {
		north = util.empty_sprite(), east = section("east", color, 90, 104, 4, -20, true),
		south = util.empty_sprite(), west = section("west", color, 94, 96, 5, -18, true),
	}
end
