--- Sprite utilities. This package can be used without Artisanal Reskins: Library.
---@class Reskins.SpriteUtils.Sprites
local sprites = {}
local util = require("util")
local icons = require("__reskins-sprite-utils__.icons")

---Convert an item-sized icon. IconData.shift is measured in pixels of the whole
---icon, not pixels of the source layer: only the caller's scale affects it.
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

-- Operate on fresh leaves, so repeated references in the input are not offset twice.
local function slice(source, index, offset)
	if source.layers then
		local layers = {}
		for i, child in ipairs(source.layers) do layers[i] = slice(child, index, offset) end
		return { layers = layers }
	end
	local layer = util.copy(source)
	local size = layer.size
	local width, height = layer.width or size, layer.height or size
	if type(size) == "table" then width, height = size[1], size[2] end
	local x, y = layer.x or 0, layer.y or 0
	if x == 0 and y == 0 and layer.position then x, y = layer.position[1], layer.position[2] end
	local dx, dy = offset(layer, index, layer.frame_count or 1, layer.line_length or 0)
	layer.x, layer.y = x + dx * width, y + dy * height
	layer.position, layer.vertically_oriented = nil, nil
	return layer
end

local function direction_offset(layer, index, frames, columns)
	layer.priority = layer.priority or "high"
	layer.scale = layer.scale or 1
	if layer.vertically_oriented then
		return 0, index * (columns > 0 and math.ceil(frames / columns) or 1)
	end
	if columns == 0 then return index * frames, 0 end
	local first = index * frames
	return first % columns, math.floor(first / columns)
end

---Split horizontal sheets or vertically stacked directions. Preserve frame
---sequences, source offsets and animation parameters at every layer depth.
---@param animation VerticallyOrientableAnimation|data.Animation
---@return data.Animation4Way
function sprites.make_4way_animation_from_spritesheet(animation)
	return {
		north = slice(animation, 0, direction_offset), east = slice(animation, 1, direction_offset),
		south = slice(animation, 2, direction_offset), west = slice(animation, 3, direction_offset),
	}
end

local function variation_offset(layer, index, frames, columns)
	if columns == 0 then columns = frames end
	return 0, index * math.ceil(frames * layer.direction_count / columns)
end

---@param variation_count integer
---@param sheet data.RotatedAnimation
---@return data.RotatedAnimationVariations
function sprites.make_rotated_animation_variations_from_spritesheet(variation_count, sheet)
	local result = {}
	for i = 1, variation_count do result[i] = slice(sheet, i - 1, variation_offset) end
	return result
end

local coordinates = {
	shift = true, collision_box = true, selection_box = true, window_bounding_box = true,
	north_position = true, east_position = true, south_position = true, west_position = true,
	position = true, circuit_wire_connection_points = true,
}
local skip = {
	fluid_boxes = true, fluid_box = true, input_fluid_box = true, output_fluid_box = true,
	energy_source = true, stripes = true, filenames = true,
}

-- Coordinates can be shared with prototypes outside the traversal. Replace
-- them rather than changing the component values in the source table.
local function scaled(value, factor)
	if type(value) == "number" then return value * factor end
	if type(value) ~= "table" then return value end
	local result = {}
	for k, v in pairs(value) do result[k] = scaled(v, factor) end
	return result
end

local function resize(node, factor, seen)
	if seen[node] then return end
	seen[node] = true
	local sprite = (node.filename or node.filenames or node.stripes) and (node.width or node.height or node.size)
	if sprite or type(node.scale) == "number" then node.scale = (node.scale or 1) * factor end
	for k, value in pairs(node) do
		if coordinates[k] then
			-- A sprite's position indexes pixels in the original file.
			if not (sprite and k == "position") then node[k] = scaled(value, factor) end
		elseif type(value) == "table" and not skip[k] then
			if k == "points" and node.sprites then
				node[k] = scaled(value, factor) -- CircuitConnectorDefinition
			else
				resize(value, factor, seen)
			end
		end
	end
end

---Resize graphics and world coordinates in place, not texture rectangles or fluid boxes.
function sprites.rescale_prototype(entity_prototype, scalar)
	if scalar ~= 1 then resize(entity_prototype, scalar, {}) end
end

---@generic T
---@param entity_prototype T
---@param scalar number
---@return T
function sprites.get_rescaled_prototype(entity_prototype, scalar)
	local copy = util.copy(entity_prototype)
	sprites.rescale_prototype(copy, scalar)
	return copy
end

-- Keep the established name for the first size. Different sizes of the same
-- source must never overwrite one another or someone else's corpse.
local variants = {}
local function resize_corpse(name, scalar)
	local source = data.raw.corpse[name]
	if not source then return name end
	local by_size = variants[source] or {}
	variants[source] = by_size
	local known = by_size[scalar]
	if known and data.raw.corpse[known.name] == known then return known.name end
	local root = "rescaled-" .. name
	local id = root
	local suffix = 1
	while data.raw.corpse[id] do
		suffix = suffix + 1
		id = root .. "-" .. suffix
	end
	local copy = sprites.get_rescaled_prototype(source, scalar)
	copy.name = id
	data:extend({ copy })
	by_size[scalar] = copy
	return id
end

---@param prototype data.EntityWithHealthPrototype
---@param scalar number
function sprites.rescale_remnants_of_prototype(prototype, scalar)
	local corpse = prototype and prototype.corpse
	if not corpse then return end
	if type(corpse) == "string" then
		prototype.corpse = resize_corpse(corpse, scalar)
	else
		local names = {}
		for i, name in ipairs(corpse) do names[i] = resize_corpse(name, scalar) end
		prototype.corpse = names
	end
end

return sprites
