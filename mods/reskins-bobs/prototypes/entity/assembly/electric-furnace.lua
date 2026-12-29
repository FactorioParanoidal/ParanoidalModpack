-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and (reskins.bobs.triggers.assembly.entities or reskins.bobs.triggers.plates.entities)) then return end

if reskins.compatibility then reskins.compatibility.triggers.minimachines.furnaces = true end

local graphics = require("__reskins-bobs__.prototypes.functions.assembly-graphics")
local skin = graphics.furnace("electric-furnace",
	{ 238, 212, 1, 1 }, { 228, 172, 10.75, 7.25 }, nil, { 24, 24, 5, 40 })
local colors = reskins.bobs.furnace_tint_index
local labels = reskins.lib.settings.get_value("reskins-bobs-do-furnace-tier-labeling") == true
local path = "__reskins-bobs__/graphics/entity/assembly/electric-furnace/"

-- Angel's filtering furnaces use the mixing picture but retain their fluid boxes.
local filtering = mods["angelssmelting"] and "mixing" or "chemical-mixing"
local filter_icon = "bob-electric-" .. filtering .. "-furnace"
local furnaces = {
	["electric-furnace"] = { icon_name = "electric-furnace", furnace = "standard", tier = 3, type = "furnace", tint = colors.standard },
	["bob-electric-furnace-2"] = { icon_name = "electric-furnace", furnace = "standard", tier = 4, type = "furnace" },
	["bob-electric-furnace-3"] = { icon_name = "electric-furnace", furnace = "standard", tier = 5, type = "furnace" },
	["bob-electric-mixing-furnace"] = { furnace = "mixing", tier = 3, type = "assembling-machine", tint = colors.mixing },
	["bob-electric-chemical-furnace"] = { furnace = "chemical", tier = 3, type = "assembling-machine", tint = colors.chemical, has_fluids = true },
	["bob-electric-chemical-mixing-furnace"] = { icon_name = filter_icon, furnace = filtering, tier = 4, type = "assembling-machine", has_fluids = true },
	["bob-electric-chemical-mixing-furnace-2"] = { icon_name = filter_icon, furnace = filtering, tier = 5, type = "assembling-machine", has_fluids = true },
}

local function heater()
	return {
		filename = path .. "animations/electric-furnace-heater.png", priority = "high",
		width = 60, height = 56, frame_count = 12, animation_speed = 0.5,
		shift = util.by_pixel(2, 33), draw_as_glow = true, scale = 0.5,
	}
end

local function light(kind, obstructed)
	local stem = kind == "standard" and "electric-furnace-light" or "electric-" .. kind .. "-furnace-light"
	return {
		filename = path .. "lights/" .. stem .. (obstructed and "-obstructed" or "") .. ".png",
		priority = "high", width = 238, height = 212, shift = util.by_pixel(1, 1),
		blend_mode = "additive", draw_as_glow = true, scale = 0.5,
	}
end

local function ground()
	return {
		filename = "__base__/graphics/entity/electric-furnace/electric-furnace-ground-light.png",
		blend_mode = "additive", width = 166, height = 124, shift = util.by_pixel(3, 69),
		draw_as_light = true, scale = 0.5,
	}
end

local function propeller(stem, width, height, x, y, columns)
	return { animation = {
		filename = path .. "animations/propeller-" .. stem .. ".png", priority = "high",
		width = width, height = height, frame_count = 4, line_length = columns,
		animation_speed = 0.5, shift = util.by_pixel(x, y), scale = 0.5,
	} }
end

local function effect(make, kind, directional)
	if not directional then return { fadeout = true, animation = make(kind) } end
	return {
		fadeout = true,
		north_animation = make(kind), east_animation = make(kind),
		west_animation = make(kind),
	}
end

local function remnant(stem, width, height)
	return {
		filename = path .. "remnants/" .. stem .. ".png", width = width, height = height,
		direction_count = 1, shift = util.by_pixel(-3.25, 7.25), scale = 0.5,
	}
end

local function working(kind, chemical)
	local effects = { effect(heater, kind, chemical), effect(light, kind, chemical), effect(ground, kind, chemical) }
	if kind == "chemical-mixing" then
		-- Only the working light is visible behind the south connection.
		effects[2].south_animation = light(kind, true)
		effects[4] = propeller("small", 24, 16, 1, -24)
	elseif kind == "mixing" then
		effects[4] = propeller("mixing-pair", 73, 33, -11.25, -19.75, 4)
	elseif kind == "standard" then
		effects[4] = propeller("standard-pair", 79, 60, -9.75, -26.5, 4)
	end
	return effects
end

for name, map in pairs(furnaces) do
	local entity = data.raw[map.type][name]
	if not entity then goto continue end
	local tier = reskins.lib.tiers.get_tier(map)
	local inputs = {
		type = map.type, base_entity_name = "electric-furnace", directory = reskins.bobs.directory,
		mod = "bobs", group = "assembly", particles = { medium = 2 },
		tint = map.tint or reskins.lib.tiers.get_tint(tier), icon_name = map.icon_name or name, tier_labels = labels,
	}
	reskins.lib.setup_standard_entity(name, tier, inputs)

	local corpse = data.raw.corpse[name .. "-remnants"]
	local base = remnant("electric-furnace-remnants-baked", 454, 448)
	local mask = remnant("electric-furnace-remnants-mask", 214, 208)
	mask.blend_mode, mask.tint = "additive", inputs.tint
	corpse.animation = { layers = { base, mask } }
	entity.graphics_set.animation = skin.animation(inputs.icon_name, inputs.tint)
	local chemical = map.furnace == "chemical" or map.furnace == "chemical-mixing"
	entity.graphics_set.working_visualisations = working(map.furnace, chemical)
	if chemical then corpse.animation.layers[3] = remnant(map.furnace .. "-furnace-remnants-overlay", 214, 208) end

	if map.has_fluids and entity.fluid_boxes then
		for _, box in pairs(entity.fluid_boxes) do
			box.pipe_picture = reskins.bobs.furnace_pipe_pictures(inputs.tint)
			box.pipe_covers = pipecoverspictures()
		end
		entity.fluid_boxes_off_when_no_fluid_recipe = true
	end
	if name ~= "electric-furnace" then entity.graphics_set.water_reflection = skin.reflection() end
	::continue::
end
