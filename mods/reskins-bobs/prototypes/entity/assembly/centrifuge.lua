-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.assembly.entities) then return end
if reskins.compatibility then reskins.compatibility.triggers.minimachines.centrifuges = true end

local body = require("__reskins-bobs__.prototypes.functions.machine-graphics")
local root = "__reskins-bobs__/graphics/entity/assembly/centrifuge/"
local original = root .. "base-2.0/centrifuge-"
local inputs = {
	type = "assembling-machine", icon_name = "centrifuge", base_entity_name = "centrifuge",
	mod = "bobs", group = "assembly", particles = { big = 1, medium = 2 },
}
local tier_map = {
	["centrifuge"] = { tier = 1, prog_tier = 3 },
	["bob-centrifuge-2"] = { tier = 2, prog_tier = 4 },
	["bob-centrifuge-3"] = { tier = 3, prog_tier = 5 },
}

local function layer(filename, w, h, x, y)
	return {
		filename = filename, priority = "high", scale = 0.5, line_length = 8,
		width = w, height = h, frame_count = 64, shift = util.by_pixel(x, y),
	}
end

local function shadow(part, w, h, x, y)
	local sprite = layer(original .. part .. "-shadow.png", w, h, x, y)
	sprite.draw_as_shadow = true
	return sprite
end

local function mask(part, tint, w, h, x, y)
	local sprite = layer(root .. "centrifuge-" .. part .. "-mask.png", w, h, x, y)
	sprite.tint, sprite.blend_mode = tint, "additive"
	return sprite
end

local function light(part, w, h, x, y)
	local sprite = layer(root .. "centrifuge-" .. part .. "-light.png", w, h, x, y)
	sprite.draw_as_glow, sprite.blend_mode = true, "additive"
	return sprite
end

local function remnant(suffix)
	return {
		filename = root .. "remnants/centrifuge-remnants-" .. suffix .. ".png",
		width = 286, height = 284, direction_count = 1, shift = util.by_pixel(7, 4), scale = 0.5,
	}
end

for name, map in pairs(tier_map) do
	local entity = data.raw[inputs.type][name]
	if not entity then goto continue end
	local tier = reskins.lib.tiers.get_tier(map)
	inputs.tint = reskins.lib.tiers.get_tint(tier)
	reskins.lib.setup_standard_entity(name, tier, inputs)

	local overlay = remnant("mask")
	overlay.tint, overlay.blend_mode = inputs.tint, "additive"
	data.raw.corpse[name .. "-remnants"].animation = make_rotated_animation_variations_from_sheet(1, {
		layers = { remnant("baked"), overlay },
	})

	-- G19 A: keep the three 2.0.77 parts. The redrawn 2.1 body does not fit
	-- the tier masks. C has no tier mask, B and A have baked neutral light.
	entity.graphics_set.idle_animation = { layers = {
		body(original .. "C.png", -0.25, -26.5, "high"),
		shadow("C", 279, 152, 16.75, -10),
		body(root .. "centrifuge-B-baked.png", 23, 6.5, "high"),
		mask("B", inputs.tint, 94, 70, 24.5, 30),
		shadow("B", 251, 149, 63.25, 15.25),
		body(root .. "centrifuge-A-baked.png", -26.25, 3.5, "high"),
		mask("A", inputs.tint, 100, 83, -23, 27.25),
		shadow("A", 230, 124, 8.5, 23.5),
	} }
	entity.graphics_set.working_visualisations = {
		{
			effect = "uranium-glow", apply_recipe_tint = "primary", fadeout = true,
			light = { intensity = 0.1, size = 9.9, shift = { 0, 0 }, color = { r = 0, g = 1, b = 0 } },
		},
		{
			effect = "uranium-glow", fadeout = true, apply_recipe_tint = "primary",
			animation = { layers = {
				light("C", 190, 207, 0, -27.25),
				light("B", 131, 206, 16.75, 0.5),
				light("A", 108, 197, -23.5, -1.75),
			} },
		},
	}
	::continue::
end
