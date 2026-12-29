local tiers = require("prototypes.bio-tiers")
local base_assembler_pictures = require("__base__.prototypes.entity.assembler-pictures")
local entities = "__zzzparanoidal__/graphics/Bio_Industries_graphics/graphics/entities/"
local greenhouse_path = entities .. "bio_greenhouse/"
local farm_path = entities .. "biofarm/"
local reactor_path = entities .. "bio_reactor/"

local biofarmpipepictures = {
	north = {
		filename = "__core__/graphics/empty.png",
		priority = "low",
		width = 1,
		height = 1,
	},
	east = {
		filename = farm_path .. "biofarm_pipes/bio_farm-pipe-E.png",
		priority = "extra-high",
		width = 20,
		height = 38,
		shift = util.by_pixel(-25, 1),
	},
	south = {
		filename = farm_path .. "biofarm_pipes/bio_farm-pipe-S.png",
		priority = "extra-high",
		width = 44,
		height = 31,
		shift = util.by_pixel(0, -31.5),
	},
	west = {
		filename = farm_path .. "biofarm_pipes/bio_farm-pipe-W.png",
		priority = "extra-high",
		width = 19,
		height = 37,
		shift = util.by_pixel(25.5, 1.5),
	},
}

-- Keep the HR pipe geometry of the base assembler, except the blank north face.
local reactor_pipes = table.deepcopy(base_assembler_pictures.assembler2pipepictures)
reactor_pipes.north = {
	filename = "__core__/graphics/empty.png",
	priority = "extra-high",
	width = 1,
	height = 1,
	shift = util.by_pixel(2.5, 14),
}

-- Each tier needs its own boxes and connections, even when it uses the same pipe graphics.
local function bio_box(picture, flow, direction, x, y, layer)
	return {
		volume = 1000,
		production_type = flow,
		pipe_picture = picture,
		pipe_covers = pipecoverspictures(),
		pipe_connections = {
			{ direction = direction, flow_direction = flow, position = { x, y } },
		},
		render_layer = layer,
	}
end

local function greenhouse_boxes()
	return { bio_box(biogreenhousepipepictures(), "input", defines.direction.south, 0, -1) }
end

local function farm_boxes()
	return {
		bio_box(biofarmpipepictures, "input", defines.direction.south, -1, -5),
		bio_box(biofarmpipepictures, "input", defines.direction.south, 1, -5),
	}
end

local function reactor_boxes()
	local layer = "higher-object-under"
	return {
		bio_box(reactor_pipes, "input", defines.direction.north, 0, -1, layer),
		bio_box(reactor_pipes, "input", defines.direction.east, 1, 0, layer),
		bio_box(reactor_pipes, "input", defines.direction.south, 0, 1, layer),
		bio_box(reactor_pipes, "output", defines.direction.west, -1, -1, layer),
		bio_box(reactor_pipes, "output", defines.direction.west, -1, 1, layer),
	}
end

local function machine(family, tier, boxes)
	local spec = family[tier]
	local categories = {family.category, family[2].category}
	if tier == 3 then categories[3] = spec.category end
	return {
		type = "assembling-machine",
		name = spec.name,
		icon = spec.icon,
		icon_size = 64,
		icon_mipmaps = 4,
		minable = {hardness = 0.2, mining_time = 0.5, result = spec.name},
		crafting_categories = categories,
		crafting_speed = tier == 2 and 1.5 or 2,
		ingredient_count = 3,
		fluid_boxes = boxes,
		-- Final fixes set module_slots separately, at different stages for reactors and farms.
		module_specification = {module_slots = tier},
		allowed_effects = {"consumption", "speed", "productivity", "pollution"},
	}
end

local function growing_building(entity, tier, drain, pollution)
	entity.flags = {"placeable-neutral", "placeable-player", "player-creation"}
	entity.max_health = tier == 2 and 350 or 450
	entity.dying_explosion = "medium-explosion"
	entity.resistances = {{type = "fire", percent = 70}}
	entity.energy_source = {
		type = "electric",
		usage_priority = "primary-input",
		drain = drain,
		emissions_per_minute = {pollution = pollution},
	}
	entity.open_sound = {filename = "__base__/sound/machine-open.ogg", volume = 0.85}
	entity.close_sound = {filename = "__base__/sound/machine-close.ogg", volume = 0.75}
end

local function flicker(light)
	return {
		draw_as_light = true,
		effect = "flicker",
		apply_recipe_tint = "primary",
		animation = {layers = {light}},
	}
end

local function greenhouse(tier, energy, pollution)
	local entity = machine(tiers.greenhouse, tier, greenhouse_boxes())
	growing_building(entity, tier, "15kW", pollution)
	entity.energy_usage = energy
	entity.minable.mining_time = 0.25
	entity.collision_box = {{-1.2, -1.2}, {1.2, 1.2}}
	entity.selection_box = {{-1.5, -1.5}, {1.5, 1.5}}
	entity.corpse = "medium-remnants"
	entity.graphics_set = {
		animation = {layers = {
			{
				filename = greenhouse_path .. "bio_greenhouse-" .. tier .. ".png",
				width = 96, height = 128, frame_count = 1, line_length = 1, repeat_count = 10,
				animation_speed = 0.05, scale = 1, shift = {0, -0.5},
			},
			{
				filename = greenhouse_path .. "bio_greenhouse_shadow.png",
				width = 128, height = 64, frame_count = 1, line_length = 1, repeat_count = 10,
				animation_speed = 0.05, scale = 1, shift = {0.5, 0.5}, draw_as_shadow = true,
			},
		}},
		working_visualisations = {flicker({
			filename = greenhouse_path .. "bio_greenhouse_light_anim-test.png",
			width = 96, height = 128, frame_count = 10, line_length = 10, repeat_count = 1,
			animation_speed = 0.08, scale = 1, shift = {0, -0.5},
		})},
	}
	entity.vehicle_impact_sound = {
		{filename = "__base__/sound/car-metal-impact-2.ogg", volume = 0.65},
		{filename = "__base__/sound/car-metal-impact-3.ogg", volume = 0.65},
		{filename = "__base__/sound/car-metal-impact-4.ogg", volume = 0.65},
		{filename = "__base__/sound/car-metal-impact-5.ogg", volume = 0.65},
		{filename = "__base__/sound/car-metal-impact-6.ogg", volume = 0.65},
	}
	return entity
end

local function farm(tier, energy, pollution)
	local entity = machine(tiers.farm, tier, farm_boxes())
	growing_building(entity, tier, "50kW", pollution)
	entity.energy_usage = energy
	entity.fluid_boxes_off_when_no_fluid_recipe = true
	entity.collision_box = {{-4.2, -4.2}, {4.2, 4.2}}
	entity.selection_box = {{-4.5, -4.5}, {4.5, 4.5}}
	entity.scale_entity_info_icon = true
	entity.corpse = "big-remnants"
	entity.graphics_set = {
		animation = {layers = {
			{
				filename = farm_path .. "bio_farm-" .. tier .. ".png",
				priority = "high", width = 304, height = 400, shift = {0, -2}, scale = 1,
			},
			{
				filename = farm_path .. "bio_farm_shadow.png",
				priority = "high", width = 400, height = 400, shift = {1, -2}, scale = 1,
				draw_as_shadow = true,
			},
		}},
		working_visualisations = {flicker({
			filename = farm_path .. "bio_farm_light.png",
			width = 400, height = 400, scale = 1, shift = {1, -2}, blend_mode = "additive",
		})},
	}
	entity.vehicle_impact_sound = {
		{filename = "__base__/sound/car-wood-impact-1.ogg", volume = 0.65},
		{filename = "__base__/sound/car-wood-impact-2.ogg", volume = 0.65},
		{filename = "__base__/sound/car-wood-impact-3.ogg", volume = 0.65},
		{filename = "__base__/sound/car-wood-impact-4.ogg", volume = 0.65},
		{filename = "__base__/sound/car-wood-impact-5.ogg", volume = 0.65},
	}
	return entity
end

local function reactor(tier, energy, health)
	local entity = machine(tiers.reactor, tier, reactor_boxes())
	entity.se_allow_in_space = true
	entity.flags = {"placeable-neutral", "player-creation"}
	entity.max_health = health
	entity.corpse = "big-remnants"
	entity.fluid_boxes_off_when_no_fluid_recipe = true
	entity.collision_box = {{-1.2, -1.2}, {1.2, 1.2}}
	entity.selection_box = {{-1.5, -1.5}, {1.5, 1.5}}
	entity.graphics_set = {
		animation = {layers = {
			{
				filename = reactor_path .. "bioreactor_idle-" .. tier .. ".png",
				priority = "high", width = 91, height = 128, frame_count = 1, line_length = 1,
				repeat_count = 18, animation_speed = 0.2, scale = 1, shift = {0, -0.125},
			},
			{
				filename = reactor_path .. "bioreactor_shadow.png",
				priority = "low", width = 135, height = 128, frame_count = 1, line_length = 1,
				repeat_count = 18, animation_speed = 0.2, scale = 1, shift = {0.5, -0.125},
				draw_as_shadow = true,
			},
		}},
		working_visualisations = {{
			effect = "none",
			render_layer = "object",
			animation = {layers = {{
				filename = reactor_path .. "bioreactor_anim-" .. tier .. ".png",
				priority = "high", width = 91, height = 128, frame_count = 18, line_length = 6,
				repeat_count = 1, animation_speed = 0.2, scale = 1, shift = {0, -0.125},
			}}},
		}},
	}
	entity.energy_source = {type = "electric", usage_priority = "secondary-input"}
	entity.energy_usage = energy
	return entity
end

data:extend({
	greenhouse(2, "100kW", -12), greenhouse(3, "150kW", -18),
	farm(2, "200kW", -18), farm(3, "300kW", -27),
	reactor(2, "225kW", 150), reactor(3, "300kW", 200),
})

-- The three tiers use the same housing geometry, so the socket stays in place on upgrades.
local machines = data.raw["assembling-machine"]
for _, name in ipairs({"bi-bio-farm", "bi-bio-greenhouse", "bi-bio-reactor"}) do
	local base = machines[name]
	for tier = 2, 3 do
		local upgraded = machines[name .. "-" .. tier]
		upgraded.circuit_connector = table.deepcopy(base.circuit_connector)
		upgraded.circuit_wire_max_distance = base.circuit_wire_max_distance
	end
end
