-- Copyright (c) 2024 Kirazy. See LICENSE.
local power = reskins.bobs and reskins.bobs.triggers.power
if not (power and power.entities and power.steam) then return end

local body = require("__reskins-bobs__.prototypes.functions.machine-graphics")
local path = "__reskins-bobs__/graphics/entity/power/steam-engine/"
local inputs = {
	type = "generator", icon_name = "steam-engine", base_entity_name = "steam-engine",
	mod = "bobs", group = "power", particles = { medium = 2, big = 1 },
}
local tier_map = {
	["steam-engine"] = { tier = 1 },
	["bob-steam-engine-2"] = { tier = 2 },
	["bob-steam-engine-3"] = { tier = 3 },
	["bob-steam-engine-4"] = { tier = 4 },
	["bob-steam-engine-5"] = { tier = 5 },
}

local function remnant(suffix)
	return {
		filename = path .. "remnants/steam-engine-remnants-" .. suffix .. ".png",
		width = 462, height = 386, direction_count = 4, shift = util.by_pixel(17, 6.5), scale = 0.5,
	}
end

local function shadow(direction, w, h, x, y)
	return {
		filename = "__base__/graphics/entity/steam-engine/steam-engine-" .. direction .. "-shadow.png",
		width = w, height = h, frame_count = 32, line_length = 8,
		draw_as_shadow = true, shift = util.by_pixel(x, y), scale = 0.5,
	}
end

local vertical_axis = { north = true, east = false, south = true, west = false }

for name, map in pairs(tier_map) do
	local entity = data.raw[inputs.type][name]
	if not entity then goto continue end
	inputs.tint = reskins.lib.tiers.get_tint(map.tier)
	reskins.lib.setup_standard_entity(name, map.tier, inputs)

	local overlay = remnant("mask")
	overlay.tint, overlay.blend_mode = inputs.tint, "additive"
	data.raw.corpse[name .. "-remnants"].animation = make_rotated_animation_variations_from_sheet(1, {
		layers = { remnant("baked"), overlay },
	})

	-- The horizontal mask repeats a single frame; the vertical mask moves.
	local horizontal = { layers = {
		body(path .. "steam-engine-H-baked.png", 1, -4.75),
		{
			filename = path .. "steam-engine-H-mask.png", width = 283, height = 99,
			frame_count = 1, line_length = 1, repeat_count = 32, shift = util.by_pixel(2.75, -28.75),
			tint = inputs.tint, blend_mode = "additive", scale = 0.5,
		},
		shadow("H", 508, 160, 48, 24),
	} }
	local vertical = { layers = {
		body(path .. "steam-engine-V-baked.png", 4.75, -6.25, nil, true),
		{
			filename = path .. "steam-engine-V-mask.png", width = 87, height = 282,
			frame_count = 32, line_length = 8, shift = util.by_pixel(5.75, -22.5),
			tint = inputs.tint, blend_mode = "additive", scale = 0.5,
		},
		shadow("V", 330, 307, 40.5, 9.25),
	} }

	-- Factorio 2.1 stores these in pictures. Preserve each view's other fields
	-- and the shared animation on opposite sides, not across different axes.
	entity.pictures = entity.pictures or {}
	for direction, is_vertical in pairs(vertical_axis) do
		if not (entity.two_direction_only and (direction == "south" or direction == "west")) then
			local view = entity.pictures[direction] or {}
			view.animation = is_vertical and vertical or horizontal
			entity.pictures[direction] = view
		end
	end
	entity.horizontal_animation, entity.vertical_animation = nil, nil
	::continue::
end
