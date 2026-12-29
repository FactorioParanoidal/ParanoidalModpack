-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and (reskins.bobs.triggers.assembly.entities or reskins.bobs.triggers.plates.entities)) then return end

local graphics = require("__reskins-bobs__.prototypes.functions.assembly-graphics")
local skin = graphics.furnace("stone-furnace",
	{ 152, 152, 0, 1 }, { 176, 140, 12, 3 }, { 202, 180, 2, 17 }, { 16, 16, 0, 35 })
local colors = reskins.bobs.furnace_tint_index
local labels = reskins.lib.settings.get_value("reskins-bobs-do-furnace-tier-labeling") == true
local furnaces = {
	["stone-furnace"] = { type = "furnace", tint = colors.standard },
	["bob-stone-mixing-furnace"] = { type = "assembling-machine", tint = colors.mixing },
	["bob-stone-chemical-furnace"] = { type = "assembling-machine", tint = colors.chemical, chemical = true },
}

local function fire()
	return {
		filename = "__base__/graphics/entity/stone-furnace/stone-furnace-fire.png",
		priority = "extra-high", width = 41, height = 100, line_length = 8, frame_count = 48,
		draw_as_glow = true, shift = util.by_pixel(-0.75, 5.5), scale = 0.5,
	}
end

local function light(view)
	local suffix = view and "-" .. view .. "-obscure" or ""
	return {
		filename = "__reskins-bobs__/graphics/entity/assembly/stone-furnace/lights/stone-furnace-light" .. suffix .. ".png",
		blend_mode = "additive", draw_as_glow = true, width = 152, height = 172,
		repeat_count = 48, shift = util.by_pixel(0, 1), scale = 0.5,
	}
end

local function ground()
	return {
		filename = "__base__/graphics/entity/stone-furnace/stone-furnace-ground-light.png",
		blend_mode = "additive", draw_as_light = true, width = 116, height = 110,
		repeat_count = 48, shift = util.by_pixel(-1, 44), scale = 0.5,
	}
end

-- The light is visible in all four views, unlike the flame and ground glow.
local function working(flame_views, light_views)
	return { graphics.flicker(fire, flame_views), graphics.flicker(light, light_views), graphics.flicker(ground, flame_views) }
end

for name, map in pairs(furnaces) do
	local entity = data.raw[map.type][name]
	if not entity then goto continue end
	local inputs = {
		type = map.type, base_entity_name = "stone-furnace", directory = reskins.bobs.directory,
		mod = "bobs", group = "assembly", tint = map.tint, particles = { ["medium-stone"] = 2 },
		tier_labels = labels, icon_name = map.chemical and "stone-chemical-furnace" or "stone-furnace",
	}
	reskins.lib.setup_standard_entity(name, 1, inputs)
	data.raw.corpse[name .. "-remnants"].animation = skin.remnant(inputs.icon_name, inputs.tint)

	if map.chemical then
		graphics.clear_recipe_pipes(entity)
		local animation = skin.animation(inputs.icon_name, inputs.tint)
		entity.graphics_set.animation = reskins.lib.sprites.make_4way_animation_from_spritesheet(animation)
		entity.graphics_set.working_visualisations = working(
			{ north = "full", south = "full", west = "full" },
			{ north = "right-rear", east = "bottom", south = "left-front", west = "full" })
		local mirror = skin.animation(inputs.icon_name .. "-mirror", inputs.tint)
		entity.graphics_set_flipped = { animation = reskins.lib.sprites.make_4way_animation_from_spritesheet(mirror) }
		entity.graphics_set_flipped.working_visualisations = working(
			{ north = "full", east = "full", south = "full" },
			{ north = "left-rear", east = "full", south = "right-front", west = "bottom" })
	else
		entity.graphics_set.animation = skin.animation(inputs.icon_name, inputs.tint)
		entity.graphics_set.working_visualisations = working()
	end

	graphics.disable_burner_light(entity)
	if name ~= "stone-furnace" then entity.graphics_set.water_reflection = skin.reflection() end
	::continue::
end
