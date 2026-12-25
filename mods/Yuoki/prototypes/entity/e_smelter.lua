-- Factorio 2.1: base assembler pipe pictures are tables in assembler-pictures.lua (assemblerpipes.lua was removed).
local base_assembler_pictures = require("__base__.prototypes.entity.assembler-pictures")
local function assembler2pipepictures() return table.deepcopy(base_assembler_pictures.assembler2pipepictures) end
data:extend({

	{
		type = "assembling-machine",
		name = "y_charger",
		icon_size = 64,
		icon = "__Yuoki__/graphics/entity/charger_icon.png",
		flags = { "placeable-neutral", "player-creation" },
		minable = { hardness = 0.5, mining_time = 1, result = "y_charger" },
		max_health = 400,
		resistances = { { type = "physical", percent = 50 } },
		collision_box = { { -1.2, -1.2 }, { 1.2, 1.2 } },
		selection_box = { { -1.5, -1.5 }, { 1.5, 1.5 } },
		graphics_set = {
			animation = {
				layers = {
					{
						filename = "__Yuoki__/graphics/entity/charger_sheet.png",
						priority = "medium",
						width = 256,
						height = 256,
						frame_count = 16,
						line_length = 4,
						shift = { 0.5, -0.5 },
						scale = 0.5,
						animation_speed = 0.5,
					},
					{
						filename = "__Yuoki__/graphics/entity/charger_sheet.png",
						draw_as_light = true,
						priority = "medium",
						width = 256,
						height = 256,
						frame_count = 16,
						line_length = 4,
						shift = { 0.5, -0.5 },
						scale = 0.5,
						animation_speed = 0.5,
					},
				},
			},
		},
		crafting_categories = { "yuoki_charger_recipe" },
		crafting_speed = 1.0,
		energy_source = {
			type = "electric",
			input_priority = "secondary",
			usage_priority = "secondary-input",
			emissions_per_minute = { pollution = 52.5 },
		},
		energy_usage = "3500kW",
		ingredient_count = 4,
		fluid_boxes = {
			{
				volume = 200,
				production_type = "input",
				--pipe_covers = pipecoverspictures(),
				base_area = 10,
				base_level = -1,
				pipe_connections = {
					{ flow_direction = "input", direction = defines.direction.south, position = { 0, 1 } },
				},
			},
			{
				volume = 200,
				production_type = "output",
				--pipe_covers = pipecoverspictures(),
				base_level = 1,
				pipe_connections = { { flow_direction = "output", direction = defines.direction.north, position = { 0, -1 } } },
			},
		},
		fluid_boxes_off_when_no_fluid_recipe = true,

		module_slots = 2,
		allowed_effects = { "consumption", "speed", "pollution" },
	},

	{
		type = "assembling-machine",
		name = "y_smelter",
		circuit_connector = circuit_connector_definitions.create_vector(universal_connector_template, {
			{variation = 18, main_offset = util.by_pixel(28, 19)}, {variation = 18, main_offset = util.by_pixel(28, 19)},
			{variation = 18, main_offset = util.by_pixel(28, 19)}, {variation = 18, main_offset = util.by_pixel(28, 19)},
		}),
		circuit_wire_max_distance = default_circuit_wire_max_distance,
		icon_size = 64,
		icon = "__Yuoki__/graphics/entity/smelter_icon.png",
		flags = { "placeable-neutral", "player-creation" },
		minable = { hardness = 0.5, mining_time = 1, result = "y_smelter" },
		max_health = 400,
		resistances = { { type = "physical", percent = 50 } },
		collision_box = { { -1.2, -1.2 }, { 1.2, 1.2 } },
		selection_box = { { -1.5, -1.5 }, { 1.5, 1.5 } },
		graphics_set = {
			animation = {
				layers = {
					{
						filename = "__Yuoki__/graphics/entity/smelter_sheet.png",
						priority = "medium",
						width = 256,
						height = 256,
						frame_count = 36,
						line_length = 6,
						shift = { 0.5, -0.5 },
						scale = 0.5,
						animation_speed = 0.33,
					},
					{
						filename = "__Yuoki__/graphics/entity/smelter_sheet.png",
						priority = "medium",
						draw_as_light = true,
						width = 256,
						height = 256,
						frame_count = 36,
						line_length = 6,
						shift = { 0.5, -0.5 },
						scale = 0.5,
						animation_speed = 0.33,
					},
				},
			},
		},
		crafting_categories = { "yuoki_smelter_recipe" },
		crafting_speed = 1.0,
		energy_source = {
			type = "electric",
			input_priority = "secondary",
			usage_priority = "secondary-input",
			emissions_per_minute = { pollution = 7.5 },
		},
		energy_usage = "500kW",
		ingredient_count = 4,
		fluid_boxes = {
			{
				volume = 200,
				production_type = "input",
				pipe_picture = assembler2pipepictures(),
				pipe_covers = pipecoverspictures(),
				base_area = 10,
				base_level = -1,
				pipe_connections = {
					{ flow_direction = "input", direction = defines.direction.south, position = { 0, 1 } },
				},
			},
		},
		fluid_boxes_off_when_no_fluid_recipe = true,

		module_slots = 2,
		allowed_effects = { "consumption", "speed", "pollution", "productivity" },
	},
})
