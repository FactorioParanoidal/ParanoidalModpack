-- Mechanical-force shafts share the pipe geometry, not mutable picture tables.
local path = "__Yuoki__/engines/graphics/entity/shaft-pipe/"
local function sprite(file, width, height)
	return { filename = file, priority = "extra-high", width = width, height = height }
end

local function visualization(kind, index, disabled)
	return {
		filename = "__base__/graphics/entity/" .. kind .. (disabled and "/disabled-visualization.png" or "/visualization.png"),
		priority = "extra-high", x = index * 64, size = 64, scale = 0.5, flags = { "icon" },
	}
end

-- The visualization column is the four-bit connection mask (N/E/S/W).
local shapes = {
	-- field, mask, standard picture, optional red picture
	{"straight_vertical_single", 0, "pipe-straight-vertical-single.png", "pipe-straight-vertical-single-r.png"},
	{"straight_vertical", 5, "pipe-straight-vertical-single.png", "pipe-straight-vertical-single-r.png"},
	{"straight_vertical_window", 5, "pipe-straight-vertical-window.png", "pipe-r.png"},
	{"straight_horizontal_window", 10, "pipe-straight-horizontal-single.png", "pipe-straight-horizontal-single-r.png"},
	{"straight_horizontal", 10, "pipe-straight-horizontal.png"},
	{"corner_up_right", 3, "pipe-corner-up-right.png"},
	{"corner_up_left", 9, "pipe-corner-up-left.png"},
	{"corner_down_right", 6, "pipe-corner-down-right.png"},
	{"corner_down_left", 12, "pipe-corner-down-left.png"},
	{"t_up", 11, "pipe-t-up.png"}, {"t_down", 14, "pipe-t-down.png"},
	{"t_right", 7, "pipe-t-right.png"}, {"t_left", 13, "pipe-t-left.png"},
	{"cross", 15, "pipe-cross.png", "pipe-cross-r.png"},
	{"ending_up", 1, "pipe-ending-up.png", "pipe-ending-up-r.png"},
	{"ending_down", 4, "pipe-ending-down.png", "pipe-ending-down-r.png"},
	{"ending_right", 2, "pipe-ending-right.png", "pipe-ending-right-r.png"},
	{"ending_left", 8, "pipe-ending-left.png", "pipe-ending-left-r.png"},
}

local function shaft_pictures(red)
	local pictures = {
		horizontal_window_background = sprite("__core__/graphics/empty.png", 32, 32),
		vertical_window_background = sprite("__core__/graphics/empty.png", 32, 32),
		fluid_background = sprite("__core__/graphics/empty.png", 32, 20),
		low_temperature_flow = sprite("__base__/graphics/entity/pipe/fluid-flow-low-temperature.png", 160, 20),
		middle_temperature_flow = sprite("__base__/graphics/entity/pipe/fluid-flow-medium-temperature.png", 160, 20),
		high_temperature_flow = sprite("__base__/graphics/entity/pipe/fluid-flow-high-temperature.png", 160, 20),
		gas_flow = table.deepcopy(data.raw.pipe.pipe.pictures.gas_flow),
	}
	for _, shape in ipairs(shapes) do
		local key, mask = shape[1], shape[2]
		pictures[key] = sprite(path .. (red and shape[4] or shape[3]), 40, 40)
		pictures[key .. "_visualization"] = visualization("pipe", mask, false)
		pictures[key .. "_disabled_visualization"] = visualization("pipe", mask, true)
	end
	return pictures
end

local function connection(direction)
	return { direction = direction, position = {0, 0}, hide_connection_info = true }
end

local function shaft(name, red)
	local d = defines.direction
	return {
		type = "pipe", name = name, icon_size = 64, icon = path .. (red and "shaft-r-icon.png" or "shaft-icon.png"),
		flags = { "placeable-neutral", "player-creation" }, minable = { mining_time = 0.25, result = name },
		max_health = red and 70 or 100, corpse = "small-remnants",
		collision_box = {{-0.3, -0.3}, {0.3, 0.3}}, selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
		fast_replaceable_group = "pipe",
		fluid_box = {
			volume = 200,
			pipe_connections = { connection(d.north), connection(d.east), connection(d.south), connection(d.west) },
		},
		pictures = shaft_pictures(red),
		horizontal_window_bounding_box = {{-0.25, -0.25}, {0.25, 0.15625}},
		vertical_window_bounding_box = {{-0.28125, -0.40625}, {0.03125, 0.125}},
	}
end

local ends = {
	{"north", "pipe-to-ground-up"}, {"east", "pipe-to-ground-right"},
	{"south", "pipe-to-ground-down"}, {"west", "pipe-to-ground-left"},
}
local function underground(name, red)
	local images, active, disabled = {}, {}, {}
	for index, side in ipairs(ends) do
		local direction = side[1]
		images[direction] = {
			filename = path .. side[2] .. (red and "-r.png" or ".png"), priority = "high", width = 40, height = 40,
		}
		active[direction] = visualization("pipe-to-ground", index, false)
		disabled[direction] = visualization("pipe-to-ground", index, true)
	end
	local tunnel = connection(defines.direction.south)
	tunnel.connection_type, tunnel.max_underground_distance = "underground", 25
	return {
		type = "pipe-to-ground", name = name, icon_size = 64,
		icon = path .. (red and "shaft-ground-r-icon.png" or "shaft-ground-icon.png"),
		flags = { "placeable-neutral", "player-creation" }, minable = { mining_time = 0.25, result = name },
		max_health = 70, corpse = "small-remnants",
		collision_box = {{-0.29, -0.29}, {0.29, 0.2}}, selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
		fast_replaceable_group = "pipe",
		fluid_box = { volume = 200, pipe_connections = { connection(defines.direction.north), tunnel } },
		underground_sprite = {
			filename = "__core__/graphics/arrows/underground-lines.png", priority = "high", width = 64, height = 64, scale = 0.5,
		},
		pictures = images, visualization = active, disabled_visualization = disabled,
	}
end

data:extend({
	shaft("y-mftrans-shaft", false), shaft("y-mftrans-shaft-red", true),
	underground("y-mftrans-shaft-ground", false), underground("y-mftrans-shaft-ground-red", true),
})
