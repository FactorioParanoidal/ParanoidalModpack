-- Copyright (c) 2024 Kirazy. See LICENSE.
local power = reskins.bobs and reskins.bobs.triggers.power
if not (power and power.entities and power.steam) then return end

local root = "__reskins-bobs__/graphics/entity/power/heat-exchanger/"
local materials = require("__reskins-bobs__.prototypes.functions.reactor-tiers").materials
local inputs = {
	type = "boiler", icon_name = "heat-exchanger", base_entity_name = "heat-exchanger",
	mod = "bobs", group = "power", particles = { big = 3 },
}
-- Reactors start with aluminum-invar; exchangers start one material earlier.
local tiers = {
	["heat-exchanger"] = { tier = 1, prog_tier = 2, material = "base" },
	["bob-heat-exchanger-2"] = { tier = 2, prog_tier = 3, material = materials[1] },
	["bob-heat-exchanger-3"] = { tier = 3, prog_tier = 4, material = materials[2] },
	["bob-heat-exchanger-4"] = { tier = 4, prog_tier = 5, material = materials[3] },
}

-- Each rectangle is width, height and pixel shift. Only the mask and piping
-- share a rectangle; the neutral 2.1 base is not the same size as the mask.
local views = {
	north = { "N", { 270, 222, -1, 5.5 }, { 269, 221, -1.25, 5.25 }, { 274, 164, 20.5, 9 } },
	east = { "E", { 212, 302, -1.5, 1.5 }, { 211, 301, -1.75, 1.25 }, { 184, 194, 30, 9.5 } },
	south = { "S", { 260, 202, 4, 11 }, { 260, 201, 4, 10.75 }, { 311, 131, 29.75, 15.75 } },
	west = { "W", { 196, 274, 1.5, 8 }, { 196, 273, 1.5, 7.75 }, { 206, 218, 19.5, 6.5 } },
}
local function layer(filename, rect)
	return {
		filename = filename, priority = "extra-high", width = rect[1], height = rect[2],
		shift = util.by_pixel(rect[3], rect[4]), scale = 0.5,
	}
end

local function structure(view, tint, pipes)
	local stem = "heatex-" .. view[1] .. "-idle"
	local base = layer(root .. stem .. "-baked.png", view[2])
	base.line_length = 1
	local mask = layer(root .. stem .. "-mask.png", view[3])
	mask.tint, mask.blend_mode = tint, "additive"
	local piping = layer(pipes .. stem .. ".png", view[3])
	local shadow = layer("__base__/graphics/entity/boiler/boiler-" .. view[1] .. "-shadow.png", view[4])
	shadow.draw_as_shadow = true
	return { layers = { base, mask, piping, shadow } }
end

local function remnants(tint, pipes)
	return { layers = {
		{
			filename = root .. "remnants/heat-exchanger-remnants-baked.png",
			line_length = 1, width = 280, height = 276, direction_count = 4,
			shift = util.by_pixel(-0.5, 4.5), scale = 0.5,
		},
		{
			-- Reuse the north/east mask frames for south/west.
			stripes = util.multiplystripes(2, {
				{ filename = root .. "remnants/heatex-remnants-mask.png", width_in_frames = 1, height_in_frames = 2 },
			}),
			blend_mode = "additive", width = 272, height = 262, direction_count = 4,
			shift = util.by_pixel(0.5, 8), tint = tint, scale = 0.5,
		},
		{
			filename = pipes .. "heatex-remnants.png", width = 272, height = 262,
			direction_count = 4, shift = util.by_pixel(0.5, 8), scale = 0.5,
		},
	} }
end

for name, map in pairs(tiers) do
	local entity = data.raw.boiler[name]
	if not entity then goto continue end
	local tier = reskins.lib.tiers.get_tier(map)
	inputs.tint = reskins.lib.tiers.get_tint(tier)
	inputs.icon_base = "heat-exchanger-" .. map.material
	reskins.lib.setup_standard_entity(name, tier, inputs)

	local pipes = root .. "heat-pipes/" .. map.material .. "/"
	data.raw.corpse[name .. "-remnants"].animation = remnants(inputs.tint, pipes)
	entity.pictures.north.structure = structure(views.north, inputs.tint, pipes)
	entity.pictures.east.structure = structure(views.east, inputs.tint, pipes)
	entity.pictures.south.structure = structure(views.south, inputs.tint, pipes)
	entity.pictures.west.structure = structure(views.west, inputs.tint, pipes)
	entity.energy_source.pipe_covers = reskins.lib.sprites.make_4way_animation_from_spritesheet({
		filename = pipes .. "heatex-endings.png", width = 64, height = 64, direction_count = 4, scale = 0.5,
	})
	::continue::
end
