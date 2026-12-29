-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and (reskins.bobs.triggers.assembly.entities or reskins.bobs.triggers.plates.entities)) then return end

local graphics = require("__reskins-bobs__.prototypes.functions.assembly-graphics")
local skin = graphics.furnace("steel-furnace",
	{ 172, 174, -1, 2 }, { 282, 142, 38.5, 3.5 }, { 268, 238, 4, 0.5 }, { 20, 24, 0, 45 })
local colors = reskins.bobs.furnace_tint_index
local labels = reskins.lib.settings.get_value("reskins-bobs-do-furnace-tier-labeling") == true
local furnaces = {
	["steel-furnace"] = { type = "furnace", tint = colors.standard },
	["bob-fluid-furnace"] = { type = "furnace", tint = colors.standard, fluid_fuel = true },
	["bob-steel-mixing-furnace"] = { type = "assembling-machine", tint = colors.mixing },
	["bob-fluid-mixing-furnace"] = { type = "assembling-machine", tint = colors.mixing, fluid_fuel = true },
	["bob-steel-chemical-furnace"] = { type = "assembling-machine", tint = colors.chemical, chemical = true },
	["bob-fluid-chemical-furnace"] = { type = "assembling-machine", tint = colors.chemical, fluid_fuel = true, chemical = true },
}

local path = "__reskins-bobs__/graphics/entity/assembly/steel-furnace/"
local function file(stem, view)
	return path .. stem .. (view and "-" .. view or "") .. ".png"
end

local function fire(view)
	return {
		filename = file("working/steel-furnace-fire", view), priority = "high",
		line_length = 8, width = 57, height = 81, frame_count = 48,
		shift = util.by_pixel(-0.75, 5.75), draw_as_glow = true, scale = 0.5,
	}
end

local function glow()
	return {
		filename = "__base__/graphics/entity/steel-furnace/steel-furnace-glow.png",
		priority = "high", width = 60, height = 43, shift = { 0.03125, 0.640625 },
		blend_mode = "additive", draw_as_glow = true,
	}
end

local function light(view)
	return {
		filename = file("working/steel-furnace-working", view), priority = "high",
		width = 172, height = 174, shift = util.by_pixel(-1, 2),
		blend_mode = "additive", draw_as_glow = true, scale = 0.5,
	}
end

local function ground(view)
	return {
		filename = file("lights/steel-furnace-ground-light", view), priority = "high",
		draw_as_light = true, width = 152, height = 126, shift = util.by_pixel(1, 48),
		blend_mode = "additive", scale = 0.5,
	}
end

-- All four effects share visibility. Only the small vanilla glow ignores
-- the side of the obstruction. The mirrored chemical sheets swap that side.
local function working(views)
	return {
		graphics.flicker(fire, views), graphics.flicker(glow, views),
		graphics.flicker(light, views), graphics.flicker(ground, views),
	}
end

local chemical = { north = "full", south = "right", west = "full" }
local chemical_mirror = { north = "full", east = "full", south = "left" }
local fluid_chemical = { south = "right", west = "left" }
local fluid_chemical_mirror = { east = "right", south = "left" }
local fluid = { east = "right", south = "full", west = "left" }

for name, map in pairs(furnaces) do
	local entity = data.raw[map.type][name]
	if not entity then goto continue end
	local icon = map.chemical and "steel-chemical-furnace" or "steel-furnace"
	local inputs = {
		type = map.type, base_entity_name = "steel-furnace", directory = reskins.bobs.directory,
		mod = "bobs", group = "assembly", tint = map.tint, particles = { medium = 2 },
		tier_labels = labels, icon_name = icon, icon_base = map.fluid_fuel and "fluid-" .. icon or icon,
	}
	reskins.lib.setup_standard_entity(name, 2, inputs)

	-- Either a recipe connection or fluid fuel selects the four-way sheet.
	local directional = map.chemical or map.fluid_fuel
	if directional then
		graphics.clear_recipe_pipes(entity)
		if entity.energy_source and entity.energy_source.fluid_box then
			entity.energy_source.fluid_box.pipe_picture = nil
		end
	end
	local corpse = data.raw.corpse[name .. "-remnants"]
	local remnant = skin.remnant(inputs.icon_base, inputs.tint)
	if directional then
		corpse.animation = remnant
		entity.graphics_set.animation = reskins.lib.sprites.make_4way_animation_from_spritesheet(skin.animation(inputs.icon_base, inputs.tint))
	else
		corpse.animation = make_rotated_animation_variations_from_sheet(1, remnant)
		entity.graphics_set.animation = skin.animation(inputs.icon_base, inputs.tint)
	end

	if map.chemical then
		local mirror = skin.animation(inputs.icon_base .. "-mirror", inputs.tint)
		entity.graphics_set_flipped = { animation = reskins.lib.sprites.make_4way_animation_from_spritesheet(mirror) }
		entity.graphics_set.working_visualisations = working(map.fluid_fuel and fluid_chemical or chemical)
		entity.graphics_set_flipped.working_visualisations = working(map.fluid_fuel and fluid_chemical_mirror or chemical_mirror)
	elseif map.fluid_fuel then
		entity.graphics_set.working_visualisations = working(fluid)
	end
	-- Solid-fuel, non-chemical furnaces keep their existing visualisations.
	graphics.disable_burner_light(entity)
	if name ~= "steel-furnace" then entity.graphics_set.water_reflection = skin.reflection() end
	::continue::
end
