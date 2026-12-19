-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.sprites" then
	return require("__reskins-library__.api.sprites")
end

local util = require("util")
local icons = require("__reskins-library__.api.icons")
---@class Reskins.Lib.Sprites
local sprites = {
	belts = require("__reskins-library__.api.sprites.belts"),
	chemical_plants = require("__reskins-library__.api.sprites.chemical-plants"),
	pipes = require("__reskins-library__.api.sprites.pipes"),
}

---Convert an item-sized icon. IconData.shift is measured relative to the
---whole icon, not the source texture of an individual layer.
---@param icon_datum data.IconData
---@param scale? number
---@return data.Sprite
function sprites.create_sprite_from_icon(icon_datum, scale)
	local size, icon_scale = icons.layer_dimensions(icon_datum)
	scale = scale or 1
	return {
		flags = { "icon" }, filename = icon_datum.icon, size = size,
		scale = icon_scale * scale, shift = util.mul_shift(icon_datum.shift, scale / 32),
		tint = util.copy(icon_datum.tint),
	}
end

---@param icon_data data.IconData[]
---@param scale? number
---@return data.Sprite
function sprites.create_sprite_from_icons(icon_data, scale)
	assert(icon_data and icon_data[1], "'icon_data' должен содержать хотя бы один слой.")
	if #icon_data == 1 then return sprites.create_sprite_from_icon(icon_data[1], scale) end
	local layers = {}
	for i, layer in ipairs(icon_data) do layers[i] = sprites.create_sprite_from_icon(layer, scale) end
	return { layers = layers }
end

local stock_item_lights = {
	fuel = "__base__/graphics/icons/nuclear-fuel-light.png",
	rocket = "__base__/graphics/icons/atomic-bomb-light.png",
}

---@alias LightSpriteNames "atomic-artillery-shell"|"aura-bullet"|"aura-projectile"|"aura-rocket"|"aura-shotgun-shell"|"aura-warhead"|"electric-bullet"|"electric-projectile"|"electric-rocket"|"electric-shotgun-shell"|"electric-warhead"|"fuel"|"fuel-cell"|"laser-rifle-battery"|"rocket"|"rounds-magazine"
---@param light_name LightSpriteNames
---@param tint? data.Color
---@return data.Sprite
function sprites.get_sprite_light_layer(light_name, tint)
	return {
		flags = { "light", "icon" }, draw_as_light = true,
		filename = stock_item_lights[light_name] or "__reskins-library__/graphics/icons/lights/" .. light_name .. "-light.png",
		size = 64, mipmap_count = 4, scale = 0.5, tint = util.copy(tint),
	}
end

local function variation_layer(filename)
	return { filename = filename, flags = { "icon" }, size = 64, mipmap_count = 4, scale = 0.5 }
end

---Files are named `name.png`, `name-1.png`, `name-2.png`, etc.
---@param directory string
---@param sprite_name string
---@param num_variations integer
---@param is_light? boolean
---@param tint? data.Color
---@return data.SpriteVariations
function sprites.create_sprite_variations(directory, sprite_name, num_variations, is_light, tint)
	assert(type(directory) == "string" and directory ~= "", "Недопустимый параметр: `directory` должен быть непустой строкой.")
	assert(type(sprite_name) == "string" and sprite_name ~= "", "Недопустимый параметр: `sprite_name` должен быть непустой строкой.")
	assert(type(num_variations) == "number" and num_variations > 0 and num_variations % 1 == 0, "Недопустимый параметр: `num_variations` должен быть положительным целым числом.")
	local prefix = directory:gsub("/+$", "") .. "/" .. sprite_name
	local result = {}
	for n = 1, num_variations do
		local file = prefix .. (n == 1 and "" or "-" .. (n - 1)) .. ".png"
		local base = variation_layer(file)
		if is_light then
			local light = variation_layer(file)
			light.draw_as_light, light.blend_mode = true, "additive"
			light.tint = tint and util.copy(tint) or { r = 0.3, g = 0.3, b = 0.3, a = 0.3 }
			result[n] = { layers = { base, light } }
		else
			result[n] = base
		end
	end
	return result
end

---@class VerticallyOrientableAnimation : data.Animation
---@field vertically_oriented? boolean Stack directions in separate rows.
---@field layers? VerticallyOrientableAnimation[]

local function for_direction(source, index)
	if source.layers then
		local layers = {}
		for i, layer in ipairs(source.layers) do layers[i] = for_direction(layer, index) end
		return { layers = layers }
	end

	local size = source.size
	local width, height = source.width or size, source.height or size
	if type(size) == "table" then width, height = size[1], size[2] end
	local x, y = source.x or 0, source.y or 0
	if x == 0 and y == 0 and source.position then x, y = source.position[1], source.position[2] end
	local frames, columns = source.frame_count or 1, source.line_length or 0
	if source.vertically_oriented then
		local rows = columns > 0 and math.ceil(frames / columns) or 1
		y = y + index * rows * height
	elseif columns == 0 then
		x = x + index * frames * width
	else
		local first = index * frames
		x, y = x + first % columns * width, y + math.floor(first / columns) * height
	end

	-- Copy each leaf once per direction, retaining animation flags, frame
	-- sequences and future engine fields without sharing mutable sub-tables.
	local layer = util.copy(source)
	layer.position, layer.vertically_oriented = nil, nil
	layer.x, layer.y = x, y
	layer.priority, layer.scale = layer.priority or "high", layer.scale or 1
	return layer
end

---@param animation VerticallyOrientableAnimation|data.Animation
---@return data.Animation4Way|data.Sprite4Way
function sprites.make_4way_animation_from_spritesheet(animation)
	return {
		north = for_direction(animation, 0), east = for_direction(animation, 1),
		south = for_direction(animation, 2), west = for_direction(animation, 3),
	}
end

return sprites
