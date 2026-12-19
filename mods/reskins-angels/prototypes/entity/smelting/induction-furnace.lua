-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.smelting.entities) then
	return
end

local sheets = require("__reskins-angels__/prototypes/functions/split-entity-animation")

-- Set input parameters
local inputs = {
	type = "assembling-machine",
	icon_name = "induction-furnace",
	base_entity_name = "oil-refinery",
	mod = "angels",
	particles = { ["big-tint"] = 5, ["medium"] = 2 },
	group = "smelting",
	make_remnants = false,
}

local tier_map = {
	["angels-induction-furnace"] = { tier = 1 },
	["angels-induction-furnace-2"] = { tier = 2 },
	["angels-induction-furnace-3"] = { tier = 3 },
	["angels-induction-furnace-4"] = { tier = 4 },
}

local baked_graphics = {
	normal = {
		idle = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation.png",
		working = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation.png",
		baked_idle = "induction_idle",
		baked_working = "induction_working",
		width = 326,
		height = 315,
		shift = { -0.046875, -0.5859375 },
		overlap = "__reskins-angels__/graphics/entity/smelting/induction-furnace/induction-furnace-idle-baked-recipe-overlap.png",
		overlap_width = 103,
		overlap_height = 166,
		overlap_shift = { 0.9140625, -1.09375 },
	},
	flipped = {
		idle = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-idle-animation-flipped.png",
		working = "__angelssmeltinggraphics__/graphics/entity/induction-furnace/induction-furnace-animation-flipped.png",
		baked_idle = "induction_idle_flipped",
		baked_working = "induction_working_flipped",
		width = 326,
		height = 315,
		shift = { 0.046875, -0.5859375 },
		overlap = "__reskins-angels__/graphics/entity/smelting/induction-furnace/induction-furnace-idle-baked-flipped-recipe-overlap.png",
		overlap_width = 104,
		overlap_height = 166,
		overlap_shift = { -0.921875, -1.09375 },
	},
}

local function apply_baked_graphics(graphics_set, is_flipped)
	local art = is_flipped and baked_graphics.flipped or baked_graphics.normal
	local found_idle, found_working
	for _, visualisation in ipairs(graphics_set.working_visualisations) do
		local layers = visualisation.animation and visualisation.animation.layers or {}
		for i, layer in ipairs(layers) do
			if layer.filename == art.idle then
				layer.width, layer.height, layer.shift = art.width, art.height, art.shift
				layers[i] = sheets.split(art.baked_idle, layer)
				found_idle = true
			elseif layer.filename == art.working then
				layers[i] = sheets.split(art.baked_working, layer)
				found_working = true
			end
		end
	end
	assert(found_idle and found_working, "Missing induction furnace source animations")

	local flipped = is_flipped == true and "-flipped" or ""

	table.insert(graphics_set.working_visualisations, {
		always_draw = true,
		animation = {
			layers = {
				-- A small neutral correction stays above the independently tinted fluid overlay.
				{
					filename = art.overlap,
					priority = "high",
					width = art.overlap_width,
					height = art.overlap_height,
					shift = art.overlap_shift,
					line_length = 6,
					frame_count = 36,
					animation_speed = 0.5,
					scale = 0.5,
				},
				util.sprite_load("__reskins-angels__/graphics/entity/smelting/induction-furnace/induction-furnace-mask" .. flipped, {
					priority = "high",
					frame_count = 36,
					animation_speed = 0.5,
					tint = inputs.tint,
					blend_mode = "additive",
					scale = 0.5,
				}),
			},
		},
	})
end

-- Reskin entities, create and assign extra details
for name, map in pairs(tier_map) do
	---@type data.AssemblingMachinePrototype
	local entity = data.raw[inputs.type][name]
	if not entity then
		goto continue
	end

	local tier = reskins.lib.tiers.get_tier(map)
	inputs.tint = map.tint or reskins.lib.tiers.get_tint(tier)

	reskins.lib.setup_standard_entity(name, tier, inputs)

	if entity.graphics_set and entity.graphics_set.working_visualisations then
		apply_baked_graphics(entity.graphics_set, false)
	end

	if entity.graphics_set_flipped and entity.graphics_set_flipped.working_visualisations then
		apply_baked_graphics(entity.graphics_set_flipped, true)
	end

	::continue::
end
