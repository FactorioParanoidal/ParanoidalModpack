-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not mods["aai-industry"] then
	return
end
if not (reskins.bobs and reskins.bobs.triggers.assembly.entities) then
	return
end

-- We want to use the aai industry-style burner assembling machine
local entity = data.raw["assembling-machine"]["burner-assembling-machine"]

-- Verify the entity exists
if not entity then
	return
end

-- Replace only the art slots, not shared tables from a source assembler.
local graphics = {}
for key, value in pairs(entity.graphics_set or {}) do graphics[key] = value end
entity.graphics_set = graphics
graphics.animation = {
	layers = {
		-- aai-industry Base
		{
			filename = "__aai-industry__/graphics/entity/burner-assembling-machine/burner-assembling-machine.png",
			priority = "high",
			width = 214,
			height = 226,
			frame_count = 32,
			line_length = 8,
			shift = util.by_pixel(0, 2),
			scale = 0.5,
		},
		-- Shadow
		{
			filename = "__reskins-bobs__/graphics/entity/assembly/assembling-machine/shadows/assembling-machine-0-shadow.png",
			priority = "high",
			width = 264,
			height = 165,
			frame_count = 32,
			line_length = 8,
			draw_as_shadow = true,
			shift = util.by_pixel(27, 5),
			scale = 0.5,
		},
	},
}

-- Ensure the working visualisation is properly set
graphics.working_visualisations = {
	{
		fadeout = true,
		effect = "flicker",
		animation = {
			filename = "__aai-industry__/graphics/entity/burner-assembling-machine/burner-assembling-machine-light.png",
			priority = "high",
			width = 214,
			height = 226,
			blend_mode = "additive",
			draw_as_glow = true,
			shift = util.by_pixel(0, 2),
			scale = 0.5,
		},
	},
}

local small = reskins.bobs.triggers.assembly.burner_assembling_machine_is_small
local rescale = reskins.lib.prototypes.rescale_prototype
if small then
	rescale(graphics.animation, 2 / 3)
	rescale(graphics.working_visualisations, 2 / 3)
end

-- The art can survive a conversion to electricity, unlike burner-only fields.
if not entity.energy_source or entity.energy_source.type ~= "burner" then return end
local source = {}
for key, value in pairs(entity.energy_source) do source[key] = value end
entity.energy_source = source
source.light_flicker = {
	color = { 0, 0, 0 },
	minimum_light_size = 0,
	light_intensity_to_size_coefficient = 0,
}

-- Tweak smoke
source.smoke = {
	{
		name = "smoke",
		deviation = { 0.1, 0.1 },
		position = { 0.5, -1.5 },
		frequency = 7.5,
	},
}

if small then rescale(source.smoke, 2 / 3) end
