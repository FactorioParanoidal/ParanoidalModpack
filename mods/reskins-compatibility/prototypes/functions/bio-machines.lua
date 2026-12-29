-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

local lib = reskins.lib
local composite = require("__reskins-compatibility__.prototypes.functions.bio-composites")
local sheets = require("__reskins-library__.internal.machine-sheets").compatibility
local root = "__reskins-compatibility__/graphics/entity/extendedangels/"
local M = { trees = "__angelsbioprocessinggraphics__/graphics/entity/trees/" }

function M.stem(kind) return root .. kind .. "/" .. kind end

function M.sprite(file, width, height, dy, priority)
	return { filename = file .. ".png", priority = priority, width = width, height = height or width, shift = { 0, dy or 0 } }
end

function M.mask(stem, tint, width, height, dy)
	local result = M.sprite(stem .. "-mask", width, height, dy, "extra-high")
	result.blend_mode, result.tint = "additive", tint
	return result
end

function M.animated(sprite, speed)
	sprite.frame_count, sprite.line_length, sprite.animation_speed = 25, 5, speed
	return sprite
end

function M.overlay(...)
	return { always_draw = true, animation = { layers = { ... } } }
end

function M.append(graphics, visual)
	local list = graphics.working_visualisations or {}
	list[#list + 1] = visual
	graphics.working_visualisations = list
end

local function shallow(source)
	local copy = {}
	for key, value in pairs(source) do copy[key] = value end
	return copy
end

-- All Extended Angels families have three machine levels. The first is
-- unsuffixed except for tree generators and arboretums. No mutable inputs
-- cross tier boundaries, including the derived filename and tint fields.
function M.family(spec, paint)
	if not (mods["extendedangels"] and reskins.angels and reskins.angels.triggers.bioprocessing.entities) then return end
	local kind = spec.type or "assembling-machine"
	local prototypes = data.raw[kind]
	for level = 1, 3 do
		local name = spec.name .. ((level > 1 or spec.numbered) and "-" .. level or "")
		local entity = prototypes[name]
		if entity then
			local tier = lib.tiers.get_tier(level, level + (spec.offset or 0))
			local inputs = {
				type = kind, icon_name = spec.icon, icon_base = spec.icon_base, base_entity_name = "assembling-machine-1",
				mod = "compatibility", group = "extendedangels", make_remnants = false,
				particles = { big = 1, medium = 2 }, tint = lib.tiers.get_tint(tier),
			}
			lib.setup_standard_entity(name, tier, inputs)
			if spec.composite then
				-- The composite adapter owns the C1 leaf copies and the timing of the split.
				composite(entity, spec.icon)
			else
				local g = shallow(entity.graphics_set or {})
				if g.working_visualisations then g.working_visualisations = shallow(g.working_visualisations) end
				entity.graphics_set = g
			end
			paint(entity.graphics_set, inputs.tint)
		end
	end
end

function M.extractor(name, icon, offset, animated_mask)
	local stem = M.stem(icon)
	local width, height, count, columns = table.unpack(sheets[stem .. "-baked.png"], 1, 4)
	M.family({ name = name, icon = icon, offset = offset }, function(g, tint)
		-- Use the same full frame as the standalone and pack C1 passes.
		local body = M.sprite(stem .. "-baked", width, height, 0, "extra-high")
		body.frame_count, body.line_length, body.animation_speed = count, columns, 0.5
		local mask = M.mask(stem, tint, width, height)
		mask.animation_speed = body.animation_speed
		if animated_mask then mask.frame_count, mask.line_length = count, columns else mask.repeat_count = count end
		g.animation = { layers = { body, mask } }
	end)
end

function M.refugium(species, offset, width, height, dy)
	local icon = "refugium-" .. species
	M.family({ name = "angels-bio-" .. icon, icon = icon, offset = offset, composite = true }, function(g, tint)
		M.append(g, M.overlay(M.mask(M.stem(icon), tint, width, height, dy)))
	end)
end

return M
