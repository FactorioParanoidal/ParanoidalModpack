-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE.md in the project directory for license information.

if ... ~= "__reskins-library__.api.prototypes" then
	return require("__reskins-library__.api.prototypes")
end

local util = require("util")
local effects = require("__reskins-library__.internal.skin-effects")
---@class Reskins.Lib.Prototypes
local prototypes = {}

---Search in caller order, even when optional candidates leave holes.
---@param ... string
---@return string?
function prototypes.get_name_of_first_item_that_exists(...)
	for i = 1, select("#", ...) do
		local name = select(i, ...)
		if data.raw.item[name] then return name end
	end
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

-- Coordinates frequently refer to shared utility tables. Leave those untouched.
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
---@param entity_prototype table
---@param scalar number
function prototypes.rescale_prototype(entity_prototype, scalar)
	if scalar ~= 1 then resize(entity_prototype, scalar, {}) end
end

-- Preserve existing names for the first size but do not overwrite a different
-- variant when multiple machines use the same source with different scales.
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
	local copy = util.copy(source)
	copy.name = id
	prototypes.rescale_prototype(copy, scalar)
	data:extend({ copy })
	by_size[scalar] = copy
	return id
end

---@param prototype data.EntityWithHealthPrototype
---@param scalar number
function prototypes.rescale_remnants_of_prototype(prototype, scalar)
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

---@alias ParticleType "tiny-stone"|"small"|"small-stone"|"medium"|"medium-long"|"medium-stone"|"big"|"big-stone"|"big-tint"
local function tint_pictures(pictures, tint)
	if not pictures then return end
	if pictures.sheet then
		tint_pictures(pictures.sheet, tint)
	elseif pictures.sheets or pictures.layers or pictures[1] then
		for _, child in ipairs(pictures.sheets or pictures.layers or pictures) do tint_pictures(child, tint) end
	elseif not pictures.draw_as_shadow then
		pictures.tint = util.copy(tint)
	end
end

---Create a particle only; the explosion link belongs to the calling skin.
---@return data.ParticlePrototype?
function prototypes.create_particle_by_duplication(name, source_entity_name, source_particle_name, tint)
	local source = data.raw["optimized-particle"][source_entity_name .. "-" .. source_particle_name]
	if not source then return nil end
	local particle = util.copy(source)
	particle.name = "ar-" .. name .. "-" .. source_particle_name .. "-tinted"
	tint_pictures(particle.pictures, tint)
	effects.extend(name, particle)
	return particle
end

-- These two entry points historically accepted a no-argument call as a no-op.
local function duplicate_attachment(name, inputs, kind, field, prefix, suffix)
	if not name or not inputs then return end
	local target = data.raw[inputs.type] and data.raw[inputs.type][name]
	if not target then return end
	local original = inputs.base_entity_name .. suffix
	local attachment = util.copy(assert(data.raw[kind][original], "Не найден прототип " .. kind .. ": " .. original))
	attachment.name = prefix .. name .. suffix
	effects.extend(name, attachment)
	target[field] = attachment.name
	return attachment
end

function prototypes.create_explosion(name, inputs)
	return duplicate_attachment(name, inputs, "explosion", "dying_explosion", "ar-", "-explosion")
end

function prototypes.create_remnant(name, inputs)
	return duplicate_attachment(name, inputs, "corpse", "corpse", "", "-remnants")
end

return prototypes
