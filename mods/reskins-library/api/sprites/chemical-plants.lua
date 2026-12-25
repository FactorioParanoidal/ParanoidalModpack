-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

if ... ~= "__reskins-library__.api.sprites.chemical-plants" then
	return require("__reskins-library__.api.sprites.chemical-plants")
end

local util = require("util")
local pair = require("__reskins-library__.internal.baked-pair")
local base = "__base__/graphics/entity/chemical-plant/chemical-plant-"
local common = "__reskins-library__/graphics/entity/common/chemical-plant/"
---@class Reskins.Lib.Sprites.ChemicalPlants
local plants = {}

local function liquid(kind, direction, width, height, x, y)
	return {
		filename = base .. kind .. "-" .. direction .. ".png",
		frame_count = 24, line_length = 6, width = width, height = height,
		shift = util.by_pixel(x, y), scale = 0.5,
	}
end

local function smoke(channel, kind, width, height, x, y)
	return {
		apply_recipe_tint = channel, fadeout = true, constant_speed = true, render_layer = "wires",
		north_position = util.by_pixel_hr(-30, -161), east_position = util.by_pixel_hr(29, -150),
		south_position = util.by_pixel_hr(12, -134), west_position = util.by_pixel_hr(-32, -130),
		animation = {
			filename = base .. "smoke-" .. kind .. ".png", frame_count = 47, line_length = 16,
			width = width, height = height, animation_speed = 0.5, shift = util.by_pixel(x, y), scale = 0.5,
		},
	}
end

---@return data.WorkingVisualisation[]
function plants.get_standard_working_visualisations()
	return {
		{
			apply_recipe_tint = "primary",
			north_animation = liquid("liquid", "north", 66, 44, 23, 15),
			east_animation = liquid("liquid", "east", 70, 36, 0, 22),
			south_animation = liquid("liquid", "south", 66, 42, 0, 17),
			west_animation = liquid("liquid", "west", 74, 36, -10, 13),
		},
		{
			apply_recipe_tint = "secondary",
			north_animation = liquid("foam", "north", 62, 42, 24, 15),
			east_animation = liquid("foam", "east", 68, 36, 0, 22),
			south_animation = liquid("foam", "south", 60, 40, 1, 17),
			west_animation = liquid("foam", "west", 68, 28, -9, 15),
		},
		smoke("tertiary", "outer", 90, 188, -2, -40),
		smoke("quaternary", "inner", 40, 84, 0, -14),
	}
end

---@param tint data.Color
---@return data.Animation4Way
function plants.get_standard_animation(tint)
	local layers = pair(common .. "chemical-plant", tint, 220, 292, 0.5, -9, 24, 12)
	layers[3] = {
		filename = base .. "shadow.png", width = 312, height = 222, repeat_count = 24,
		shift = util.by_pixel(27, 6), draw_as_shadow = true, scale = 0.5,
	}
	return reskins.lib.sprites.make_4way_animation_from_spritesheet({ layers = layers })
end

---@param tint data.Color
---@return data.RotatedAnimationVariations
function plants.get_standard_remnants(tint)
	return { layers = pair(common .. "remnants/chemical-plant-remnants", tint, 446, 342, 16, -5.5, nil, nil, 1) }
end

return plants
