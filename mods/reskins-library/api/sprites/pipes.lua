-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.sprites.pipes" then return require("__reskins-library__.api.sprites.pipes") end

local util = require("util")
local material_path = require("__reskins-library__.api.pipe-material")
local common = "__reskins-library__/graphics/entity/common/"
local base = "__base__/graphics/entity/"
---@class Reskins.Lib.Sprites.Pipes
local pipes = {}

local function patch(axis, shift)
	return {
		filename = common .. "pipe-patches/" .. axis .. "-pipe-shadow-patch.png",
		priority = "high", width = 128, height = 128, draw_as_shadow = true,
		shift = util.copy(shift), scale = 0.5,
	}
end

function pipes.get_vertical_pipe_shadow(shift) return patch("vertical", shift) end
function pipes.get_horizontal_pipe_shadow(shift) return patch("horizontal", shift) end

local function texture(file, size)
	return { filename = file, priority = "extra-high", width = size, height = size, scale = 0.5 }
end

local function pair(path, stem, shadow, side)
	local cast = texture(shadow, side)
	cast.draw_as_shadow = true
	return { layers = { texture(path .. "/" .. stem .. ".png", side), cast } }
end

-- All materials use the same silhouettes. Only the single upright section
-- has a larger frame; the window variants use the ordinary straight shadows.
local sections = {}
for _, key in ipairs({
	"straight_vertical_single", "straight_vertical", "straight_vertical_window", "straight_horizontal_window", "straight_horizontal",
	"corner_up_right", "corner_up_left", "corner_down_right", "corner_down_left",
	"t_up", "t_down", "t_right", "t_left", "cross", "ending_up", "ending_down", "ending_right", "ending_left",
}) do
	local stem = "pipe-" .. key:gsub("_", "-")
	sections[key] = {
		stem = stem, size = key == "straight_vertical_single" and 160 or 128,
		shadow = common .. "pipe/shadows/" .. stem:gsub("%-window$", "") .. "-shadow.png",
	}
end

local function flow(temperature)
	return {
		filename = base .. "pipe/fluid-flow-" .. temperature .. "-temperature.png",
		priority = "extra-high", width = 160, height = 18,
	}
end

---@param material_type PipeMaterialType
---@return data.PipePictures
function pipes.get_pipe(material_type)
	local path = material_path("entity", "pipe", material_type)
	local pictures = {
		horizontal_window_background = texture(path .. "/pipe-horizontal-window-background.png", 128),
		vertical_window_background = texture(path .. "/pipe-vertical-window-background.png", 128),
		fluid_background = { filename = base .. "pipe/fluid-background.png", priority = "extra-high", width = 64, height = 40, scale = 0.5 },
		low_temperature_flow = flow("low"), middle_temperature_flow = flow("medium"), high_temperature_flow = flow("high"),
		gas_flow = { filename = base .. "pipe/steam.png", priority = "extra-high", line_length = 10, width = 48, height = 30, frame_count = 60 },
	}
	for key, section in pairs(sections) do
		pictures[key] = pair(path, section.stem, section.shadow, section.size)
	end
	return pictures
end

local directions = { north = "up", east = "right", south = "down", west = "left" }

---@param material_type PipeMaterialType
---@return data.Sprite4Way
function pipes.get_pipe_to_ground(material_type)
	local path = material_path("entity", "pipe-to-ground", material_type)
	local pictures = {}
	for direction, suffix in pairs(directions) do
		local stem = "pipe-to-ground-" .. suffix
		pictures[direction] = pair(path, stem, common .. "pipe-to-ground/shadows/" .. stem .. "-shadow.png", 128)
	end
	return pictures
end

---@param material_type PipeMaterialType
---@return data.Sprite4Way
function pipes.get_pipe_covers(material_type)
	local path = material_path("entity", "pipe-covers", material_type)
	local covers = {}
	for direction in pairs(directions) do
		local stem = "pipe-cover-" .. direction
		-- The south shadow is the Base asset also used by Paranoidal's late atlas map.
		local shadow = direction == "south" and base .. "pipe-covers/" or common .. "pipe-covers/shadows/"
		covers[direction] = pair(path, stem, shadow .. stem .. "-shadow.png", 128)
	end
	return covers
end

local function remnant_path(kind, material)
	local path = material == "iron" and base .. kind or material_path("entity", kind, material)
	return path .. "/remnants/" .. kind .. "-remnants.png"
end

---@param material_type PipeMaterialType
---@return data.RotatedAnimationVariations
function pipes.get_pipe_remnants(material_type)
	return make_rotated_animation_variations_from_sheet(2, {
		filename = remnant_path("pipe", material_type), width = 122, height = 120,
		line_length = 1, direction_count = 2, shift = util.by_pixel(1.5, 2.5), scale = 0.5,
	})
end

---@param material_type PipeMaterialType
---@return data.RotatedAnimationVariations
function pipes.get_pipe_to_ground_remnants(material_type)
	return {
		filename = remnant_path("pipe-to-ground", material_type), width = 90, height = 80,
		line_length = 1, direction_count = 1, shift = util.by_pixel(0.5, -3), scale = 0.5,
	}
end

return pipes
