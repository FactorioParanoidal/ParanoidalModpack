-- AQE and crystal units use the same frame layout, not the same mutable sprites.
local function large_graphics(idle, charge, discharge, cooldown, light_size)
	local function animation(file)
		return {
			filename = "__Yuoki__/graphics/gfx/" .. file,
			width = 384, height = 384, scale = 0.5, shift = {1, -1},
			line_length = 2, frame_count = 4, animation_speed = 0.1,
		}
	end
	return {
		picture = {
			filename = "__Yuoki__/graphics/gfx/" .. idle, priority = "extra-high",
			width = 384, height = 384, scale = 0.5, shift = {1, -1},
		},
		charge_animation = animation(charge), charge_cooldown = cooldown,
		charge_light = { intensity = 0.3, size = light_size },
		discharge_animation = animation(discharge), discharge_cooldown = cooldown * 2,
		discharge_light = { intensity = 0.7, size = light_size },
	}
end

local function compensator_sheet(file, frames)
	return {
		filename = "__Yuoki__/graphics/gfx/" .. file, priority = frames == 1 and "extra-high" or nil,
		width = 160, height = 160, shift = {0, -0.875}, line_length = frames, frame_count = frames,
	}
end

local function accumulator(name, icon, half_size, health, mining_time, capacity, flow, graphics)
	local edge = half_size - 0.3
	return {
		type = "accumulator", name = name,
		icon_size = 64, icon = "__Yuoki__/graphics/icons/" .. icon,
		flags = { "placeable-neutral", "player-creation" },
		minable = { mining_time = mining_time, result = name },
		max_health = health, corpse = "medium-remnants",
		collision_box = { {-edge, -edge}, {edge, edge} },
		selection_box = { {-half_size, -half_size}, {half_size, half_size} },
		energy_source = {
			type = "electric", usage_priority = "tertiary", buffer_capacity = capacity,
			input_flow_limit = flow, output_flow_limit = flow,
		},
		chargable_graphics = graphics,
		circuit_connector = circuit_connector_definitions.create_single(universal_connector_template,
			{variation = 26, main_offset = util.by_pixel(21, 21), shadow_offset = util.by_pixel(27, 26), show_shadow = true}),
		circuit_wire_max_distance = 15.5,
		default_output_signal = { type = "virtual", name = "signal-A" },
	}
end

data:extend({
	{
		type = "electric-pole", name = "y-substation-h",
		icon_size = 64, icon = "__Yuoki__/graphics/entity/substation-h-icon.png",
		flags = { "placeable-neutral", "player-creation" },
		minable = { mining_time = 0.5, result = "y-substation-h" },
		max_health = 250, corpse = "medium-remnants",
		resistances = { { type = "fire", percent = 90 } },
		collision_box = { { -0.8, -0.8 }, { 0.8, 0.8 } },
		selection_box = { { -1, -1 }, { 1, 1 } },
		drawing_box = { { -1, -1.5 }, { 1, 1 } },
		maximum_wire_distance = 64, supply_area_distance = 32,
		pictures = {
			filename = "__Yuoki__/graphics/entity/substation-h.png", priority = "high",
			width = 192, height = 192, axially_symmetrical = false, direction_count = 1, shift = { 1.9375, -2 },
		},
		connection_points = {{
			shadow = { copper = {3.5, 0.30}, green = {3.5, 0.30}, red = {3.5, 0.30} },
			wire = { copper = {0, -4.5}, green = {-0.2, -4.5}, red = {0.2, -4.5} },
		}},
		radius_visualisation_picture = {
			filename = "__base__/graphics/entity/small-electric-pole/electric-pole-radius-visualization.png",
			width = 12, height = 12, priority = "extra-high-no-scale",
		},
	},
	accumulator("y-accumulator-b-tx", "aqe-icon.png", 2, 800, 0.5, "200MJ", "20MW",
		large_graphics("aqe-idle.png", "aqe-charge.png", "aqe-discharge.png", 60, 15)),
	accumulator("y-accumulator-crystal-m", "accu_crystal-m-icon.png", 2, 1000, 0.5, "600MJ", "40MW",
		large_graphics("accu_crystal_idle.png", "accu_crystal_charge.png", "accu_crystal_discharge.png", 30, 25)),
	accumulator("y_compensator_25", "compensator25-icon.png", 1.5, 400, 1, "50MJ", "8MW", {
		picture = compensator_sheet("compensator25_idle.png", 1),
		charge_animation = compensator_sheet("comp25c.png", 7), charge_cooldown = 10,
		charge_light = { intensity = 0.3, size = 25 },
		discharge_animation = compensator_sheet("comp25d.png", 7), discharge_cooldown = 10,
		discharge_light = { intensity = 0.7, size = 25 },
	}),
})
