local function small(file, x, y)
	return { layers = {{
		filename = "__Yuoki__/engines/graphics/entity/" .. file, width = 96, height = 96,
		shift = {x, y}, frame_count = 1, line_length = 1,
	}} }
end

local function medium(file, y)
	return { layers = {{
		filename = "__Yuoki__/engines/graphics/entity/" .. file, width = 256, height = 256,
		shift = {0.5, y}, frame_count = 4, line_length = 2, scale = 0.5, animation_speed = 0.25,
	}} }
end

local function motor(name, icon, category, collision, selection, outputs, animation)
	return {
		type = "assembling-machine", name = name, icon_size = 64, icon = "__Yuoki__/engines/graphics/entity/" .. icon,
		flags = { "placeable-neutral", "placeable-player", "player-creation" },
		minable = { mining_time = 0.5, result = name }, max_health = 150, corpse = "medium-remnants",
		fluid_boxes = {{ volume = 200, production_type = "output", pipe_connections = outputs }},
		collision_box = collision, selection_box = {{-selection, -selection}, {selection, selection}},
		graphics_set = { animation = animation }, crafting_categories = {category}, crafting_speed = 1,
		allowed_effects = { "speed", "pollution" },
		energy_source = {
			type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = 3.5},
		},
		energy_usage = "350kW", ingredient_count = 1, order = "a", subgroup = "yie-engines",
	}
end

data:extend({
	motor("y-emotor-s", "e-motor-icon.png", "yrcat-mf1c", {{-0.5, -0.7}, {0.7, 0.7}}, 1, {
		{ flow_direction = "output", direction = defines.direction.north, position = {0.5, -0.5} },
	}, {
		north = small("e-motor-n.png", 0.5, -0.03), east = small("e-motor-e.png", -0.09, 0.53),
		south = small("e-motor-s.png", -0.5, 0.13), west = small("e-motor-w.png", 0.13, -0.47),
	}),
	motor("ye_emotor_m", "e-motor-m_icon.png", "yrcat_motor", {{-1.2, -1.2}, {1.2, 1.2}}, 1.5, {
		{ flow_direction = "output", direction = defines.direction.north, position = {0, -1} },
		{ flow_direction = "output", direction = defines.direction.south, position = {0, 1} },
	}, {
		north = medium("emotor-m_ns.png", -0.375), east = medium("emotor-m_we.png", 0),
		south = medium("emotor-m_ns.png", -0.375), west = medium("emotor-m_we.png", 0),
	}),
})
