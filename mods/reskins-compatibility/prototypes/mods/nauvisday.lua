-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (mods["NauvisDay"] and reskins.bobs and reskins.bobs.triggers.greenhouse.entities) then return end
local entity = data.raw["assembling-machine"]["dead-greenhouse"]
if not entity then return end
local lib = reskins.lib
lib.setup_standard_entity(entity.name, 0, {
	type = entity.type, icon_name = "dead-greenhouse", base_entity_name = "lab",
	mod = "compatibility", group = "nauvisday", icon_layers = 1,
})
local root = "__reskins-compatibility__/graphics/entity/nauvisday/dead-greenhouse/dead-greenhouse-"
local function sheet(suffix)
	return { filename = root .. suffix .. ".png", width = 194, height = 192, shift = util.by_pixel(0, 0), scale = 0.5 }
end
local light = sheet("light")
light.draw_as_light = true
local split = lib.sprites.make_4way_animation_from_spritesheet
local base, glow = split(sheet("base")), split({ layers = { sheet("lit"), light } })
local animation, working = {}, { fadeout = true }
for _, direction in ipairs({ "north", "east", "south", "west" }) do
	animation[direction] = { layers = {
		base[direction],
		{ filename = "__base__/graphics/entity/lab/lab-integration.png", width = 242, height = 162, shift = util.by_pixel(0, 15.5), scale = 0.5 },
		{ filename = "__base__/graphics/entity/lab/lab-shadow.png", width = 242, height = 136, shift = util.by_pixel(13, 11), scale = 0.5, draw_as_shadow = true },
	} }
	working[direction .. "_animation"] = glow[direction]
end
local graphics = entity.graphics_set or {}
entity.graphics_set = graphics
graphics.animation, graphics.idle_animation = animation, nil
graphics.working_visualisations = { working }
local box = entity.fluid_boxes and entity.fluid_boxes[1]
if box then
	local shadow = lib.sprites.pipes.get_vertical_pipe_shadow
	graphics.working_visualisations[2] = { always_draw = true, north_animation = shadow({ 0, -1 }), south_animation = shadow({ 0, 1 }) }
	box.pipe_picture = nil
	box.secondary_draw_orders = { east = 3, west = 3, south = 3 }
end
if entity.energy_source and entity.energy_source.type == "burner" then
	entity.energy_source.light_flicker = { color = { 0, 0, 0 }, minimum_light_size = 0, light_intensity_to_size_coefficient = 0 }
end
