-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.warfare.entities) then return end

local name = "bob-reinforced-wall"
local entity = data.raw.wall[name]
if not entity then return end

local root = "__reskins-bobs__/graphics/entity/warfare/reinforced-wall/"
local inputs = {
	type = "wall", base_entity_name = "wall", mod = "bobs",
	particles = { ["tiny-stone"] = 3, ["small-stone"] = 2, ["medium-stone"] = 1 },
	icon_filename = "__reskins-bobs__/graphics/icons/warfare/reinforced-wall/wall.png",
}
if mods.NauvisDay then inputs.make_explosions = false end

local lib = reskins.lib
lib.set_inputs_defaults(inputs)
if inputs.make_explosions then
	lib.create_explosion(name, inputs)
	for particle, index in pairs(inputs.particles) do
		local tint = util.color(particle == "medium-stone" and "#9584ab" or "#a793bf")
		lib.create_particle(name, inputs.base_entity_name, lib.particle_index[particle], index, tint)
	end
end
lib.create_remnant(name, inputs)
lib.construct_icon(name, 0, inputs)
data.raw.corpse[name .. "-remnants"].animation = make_rotated_animation_variations_from_sheet(4, {
	filename = root .. "remnants/reinforced-wall-remnants.png",
	width = 118, height = 114, direction_count = 2, shift = util.by_pixel(3, 7.5), scale = 0.5,
})

-- The wall has multiple variants, the shadow repeats a single sprite.
-- Connection patches use sheets instead of layers and have no repeat count.
local function body(part, width, height, y, count)
	return {
		filename = root .. "reinforced-wall-" .. part .. ".png", priority = "extra-high",
		width = width, height = height, variation_count = count, line_length = count,
		shift = util.by_pixel(0, y), scale = 0.5,
	}
end

local function shadow(part, width, height, x, y, count)
	return {
		filename = root .. "shadows/reinforced-wall-" .. part .. "-shadow.png", priority = "extra-high",
		width = width, height = height, repeat_count = count, draw_as_shadow = true,
		shift = util.by_pixel(x, y), scale = 0.5,
	}
end

local function section(part, count, height, y, shadow_width, shadow_height, dx, dy)
	return { layers = {
		body(part, 64, height, y, count),
		shadow(part, shadow_width, shadow_height, dx, dy, count),
	} }
end

entity.pictures = {
	single = section("single", 2, 86, -5, 98, 60, 10, 17),
	straight_vertical = section("vertical", 5, 134, 8, 98, 110, 10, 29),
	straight_horizontal = section("horizontal", 6, 92, -2, 124, 68, 14, 15),
	corner_right_down = section("corner-right", 2, 128, 7, 124, 120, 17, 28),
	corner_left_down = section("corner-left", 2, 134, 7, 102, 120, 9, 28),
	t_up = section("t", 4, 134, 7, 124, 120, 14, 28),
	ending_right = section("ending-right", 2, 92, -3, 124, 68, 17, 15),
	ending_left = section("ending-left", 2, 92, -3, 102, 68, 9, 15),
	filling = body("filling", 48, 56, -1, 8),
	water_connection_patch = { sheets = { body("patch", 116, 128, -2), shadow("patch", 144, 100, 9, 15) } },
	gate_connection_patch = { sheets = { body("gate", 82, 108, -7), shadow("gate", 130, 78, 14, 18) } },
}
