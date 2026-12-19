local excavation = require("prototypes.entity.excavation")
local pictures = require("__base__.prototypes.entity.assembler-pictures")

-- All three machines have their fluid inlet on the north edge and outlet on the south.
local function fluid_box(input, picture, draw_order)
	local flow = input and "input" or "output"
	return {
		volume = 200, production_type = flow, pipe_covers = pipecoverspictures(),
		pipe_picture = picture and table.deepcopy(picture),
		pipe_connections = {{
			flow_direction = flow, direction = input and defines.direction.north or defines.direction.south,
			position = {0, input and -1 or 1},
		}},
		secondary_draw_orders = draw_order and {north = -1} or nil,
	}
end

local function atomic_machine(spec)
	local size, columns = spec.size, spec.columns
	return {
		type = "assembling-machine", name = spec.name, icon_size = 64, icon = "__Yuoki__/graphics/" .. spec.icon,
		flags = { "placeable-neutral", "placeable-player", "player-creation" },
		minable = { mining_time = 0.5, result = spec.name }, max_health = spec.health, corpse = "big-remnants",
		resistances = { {type = "physical", percent = 60}, {type = "fire", percent = 70} },
		fluid_boxes = { fluid_box(true, spec.pipe, spec.draw_order), fluid_box(false, spec.pipe, spec.draw_order) },
		fluid_boxes_off_when_no_fluid_recipe = true,
		collision_box = {{-1.2, -1.2}, {1.2, 1.2}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
		fast_replaceable_group = "assembling-machine",
		graphics_set = { animation = { layers = {{
			filename = "__Yuoki__/graphics/entity/" .. spec.sheet, priority = "high",
			width = size, height = size, frame_count = columns * columns, line_length = columns,
			animation_speed = spec.animation_speed, shift = spec.shift, scale = 0.5,
		}} } },
		crafting_categories = {spec.category}, crafting_speed = spec.speed,
		energy_source = {
			type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = spec.pollution},
		},
		energy_usage = spec.power, ingredient_count = spec.ingredients, module_slots = spec.slots,
		allowed_effects = { "consumption", "speed", "productivity", "pollution" }, order = spec.order,
		quality_affects_energy_usage = true, energy_usage_quality_multiplier = yi.lib.get_quality_multiplier(),
	}
end

data:extend({
	excavation.drill(false),
	excavation.washer(false),
	atomic_machine({
		name = "y-atomic-quantum-composer", icon = "entity/space-assembly-icon.png", health = 1500,
		draw_order = true, sheet = "composer_sheet.png", size = 320, columns = 5,
		animation_speed = 0.25, shift = {0.46875, -0.375}, category = "yuoki-wonder", speed = 3,
		pollution = 8, power = "4000kW", ingredients = 6, slots = 4, order = "w[wonders]",
	}),
	atomic_machine({
		name = "y-atomic-constructor", icon = "icons/cimota_64.png", health = 500,
		pipe = pictures.assembler2pipepictures, draw_order = true, sheet = "cimota_sheet.png", size = 256, columns = 4,
		animation_speed = 0.25, shift = {0.5, -0.0625}, category = "yuoki-atomics", speed = 2,
		pollution = 5, power = "1200kW", ingredients = 5, slots = 2, order = "a[atomics]",
	}),
	atomic_machine({
		name = "y-alien-infuser", icon = "icons/alien_infuser_64.png", health = 800,
		pipe = pictures.assembler3pipepictures, sheet = "infuser_sheet_v2.png", size = 256, columns = 4,
		animation_speed = 0.5, shift = {0.5, -0.5}, category = "yuoki-alien", speed = 1,
		pollution = 25, power = "100MW", ingredients = 3, slots = 2, order = "a[atomics]",
	}),
})
