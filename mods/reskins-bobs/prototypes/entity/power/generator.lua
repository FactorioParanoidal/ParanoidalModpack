-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.bobs and reskins.bobs.triggers.power.entities) then
	return
end
if not (reskins.bobs and reskins.bobs.triggers.power.fluidgenerator) then
	return
end

-- Set input parameters
local inputs = {
	type = "generator",
	icon_name = "fluid-generator",
	base_entity_name = "steam-turbine",
	mod = "bobs",
	group = "power",
	particles = { ["medium"] = 2, ["big"] = 1 },
	make_remnants = false,
}

-- Determine which tint we're using for the bob-hydrazine-generator
if reskins.lib.settings.get_value("reskins-bobs-hydrazine-is-blue") == true then
	reskins.bobs.hydrazine_tint = util.color("#7ac1de")
else
	reskins.bobs.hydrazine_tint = nil
end

local fluid_generators = {
	["bob-fluid-generator"] = { tier = 1, prog_tier = 2, frequency = 2 / 16 },
	["bob-fluid-generator-2"] = { tier = 2, prog_tier = 3, frequency = 3 / 16 },
	["bob-fluid-generator-3"] = { tier = 3, prog_tier = 4, frequency = 4 / 16 },
	["bob-hydrazine-generator"] = { tier = 4, prog_tier = 5, frequency = 5 / 16, tint = reskins.bobs.hydrazine_tint },
}

local function setup_fluid_generator(tint)
	return {
		layers = {
			-- Base
			{
				filename = "__reskins-bobs__/graphics/entity/power/fluid-generator/fluid-generator-base-baked.png",
				width = 202,
				height = 260,
				frame_count = 8,
				line_length = 4,
				shift = util.by_pixel(2.5, -11),
				scale = 0.5,
			},
			-- Mask
			{
				filename = "__reskins-bobs__/graphics/entity/power/fluid-generator/fluid-generator-mask.png",
				blend_mode = "additive",
				width = 202,
				height = 260,
				repeat_count = 8,
				tint = tint,
				shift = util.by_pixel(2.5, -11),
				scale = 0.5,
			},
			-- Shadow
			{
				filename = "__reskins-bobs__/graphics/entity/power/fluid-generator/fluid-generator-shadow.png",
				width = 324,
				height = 260,
				repeat_count = 8,
				draw_as_shadow = true,
				shift = util.by_pixel(33, -11),
				scale = 0.5,
			},
		},
	}
end

-- Reskin entities, create and assign extra details
for name, map in pairs(fluid_generators) do
	---@type data.GeneratorPrototype
	local entity = data.raw[inputs.type][name]
	if not entity then
		goto continue
	end

	local tier = reskins.lib.tiers.get_tier(map)
	inputs.tint = map.tint or reskins.lib.tiers.get_tint(tier)

	reskins.lib.setup_standard_entity(name, tier, inputs)

	-- Replace only the animation; skins can also supply per-direction lights.
	local pictures = {}
	for key, value in pairs(entity.pictures or {}) do pictures[key] = value end
	local directions = entity.two_direction_only and {"north", "east"} or {"north", "east", "south", "west"}
	for _, direction in ipairs(directions) do
		local view = {}
		for key, value in pairs(pictures[direction] or {}) do
			if key ~= "animation" then view[key] = table.deepcopy(value) end
		end
		view.animation = setup_fluid_generator(table.deepcopy(inputs.tint))
		pictures[direction] = view
	end
	entity.pictures = pictures
	entity.smoke = {{
		name = name == "bob-hydrazine-generator" and "light-smoke" or "smoke",
		north_position = util.by_pixel(-30, -44), east_position = util.by_pixel(-30, -44),
		frequency = map.frequency, starting_vertical_speed = 0.08, starting_frame_deviation = 60,
	}}

	entity.water_reflection = {
		pictures = {
			filename = "__reskins-bobs__/graphics/entity/power/fluid-generator/fluid-generator-reflection.png",
			priority = "extra-high",
			width = 28,
			height = 36,
			shift = util.by_pixel(5, 60),
			variation_count = 1,
			scale = 5,
		},
		rotate = false,
		orientation_to_variation = false,
	}

	::continue::
end
