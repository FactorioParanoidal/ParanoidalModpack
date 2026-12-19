-- Crystallisation line. Each machine owns its fluid boxes and animation layers.
local pipe_picture = require("__base__.prototypes.entity.assembler-pictures").assembler2pipepictures
local path = "__Yuoki__/graphics/entity/"
local d = defines.direction

local function animation(file, size, frames, shift, columns)
	return {layers = {{
		filename = path .. file, priority = "medium", width = size, height = size,
		frame_count = frames, line_length = columns, shift = shift, scale = 0.5, animation_speed = 0.5,
	}}}
end

local function port(flow, direction, x, y)
	return {flow_direction = flow, direction = direction, position = {x, y}}
end

local function box(connections, picture, uncovered)
	return {
		volume = 200, production_type = connections[1].flow_direction, pipe_connections = connections,
		pipe_picture = picture and table.deepcopy(pipe_picture),
		pipe_covers = not uncovered and pipecoverspictures() or nil,
		secondary_draw_orders = {north = -1},
	}
end

local function machine(name, icon, category, power, pollution, graphics, boxes)
	return {
		type = "assembling-machine", name = name, icon = path .. icon, icon_size = 64,
		flags = {"placeable-neutral", "player-creation"}, minable = {mining_time = 0.5, result = name},
		max_health = 400, resistances = {{type = "physical", percent = 50}},
		collision_box = {{-1.2, -1.2}, {1.2, 1.2}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
		graphics_set = {animation = graphics}, crafting_categories = {category}, crafting_speed = 1,
		energy_source = {type = "electric", usage_priority = "secondary-input", emissions_per_minute = {pollution = pollution}},
		energy_usage = power, ingredient_count = 5, fluid_boxes = boxes, fluid_boxes_off_when_no_fluid_recipe = true,
		module_slots = 1, allowed_effects = {"consumption", "speed", "productivity", "pollution"},
	}
end

local pump = {}
for _, direction in ipairs({"north", "east", "south", "west"}) do
	pump[direction] = animation("hppump_" .. direction:sub(1, 1) .. ".png", 320, 1, {0, 0})
end

data:extend({
	machine("y_trockner", "base_factory_icon.png", "yrcat_trockner", "2000kW", 3.75,
		animation("base_factory_sheet.png", 256, 6, {0, 0}), {box({port("input", d.north, 0, -1)}, true)}),
	machine("y_mixer_emu", "water_mixer_icon.png", "yrcat_emulsion", "750kW", 3.75,
		animation("water_mixer_sheet.png", 256, 16, {0.5, -0.5}, 4), {
			box({port("input", d.north, 0, -1)}, nil, true), box({port("output", d.south, 0, 1)}),
		}),
	machine("y_crystalizer", "crys_icon.png", "yrcat_crystalize", "2000kW", 10,
		animation("crys.png", 256, 1, {0.5, -0.25}), {box({port("input", d.north, 0, -1)}, true)}),
	machine("y_hppump", "hppump_icon.png", "yrcat_hppump", "500kW", 2.5, pump, {
		box({port("input", d.south, 0, 1)}),
		box({port("output", d.west, -1, 0), port("output", d.east, 1, 0)}),
	}),
})
