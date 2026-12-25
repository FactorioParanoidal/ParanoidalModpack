local parts = require "prototypes.unit-parts"
local name = "fluid-memory-unit"
local graphics = "__paranoidal-deep-storage__/graphics/"

local function tank_sprite(file)
	return {filename = graphics .. "entity/" .. file, priority = "high", size = {256, 256},
		shift = {0.25, -0.0625}, scale = 0.5}
end

local animation = tank_sprite("fluid-background.png")
animation.type, animation.name = "animation", "fluid-memory-unit-animation"
animation.priority, animation.frame_count, animation.line_length = "extra-high", 16, 8
animation.apply_runtime_tint = true

data:extend {
	parts.item(name, 50, "c[memory-units]-b[fluid-memory-unit]"),
	parts.packed(name, "c[memory-units]-b[fluid-memory-unit-with-tags]"),
	animation,
	parts.power(name, 1.2),
	{
		name = name, type = "storage-tank", icon = graphics .. "icon/fluid-memory-unit.png", icon_size = 64,
		fluid_box = {
			volume = 120000, pipe_covers = pipecoverspictures(),
			pipe_connections = {
				{position = {0, 1}, direction = defines.direction.south, hide_connection_info = true},
				{position = {0, -1}, direction = defines.direction.north, hide_connection_info = true},
				{position = {1, 0}, direction = defines.direction.east, hide_connection_info = true},
				{position = {-1, 0}, direction = defines.direction.west, hide_connection_info = true}
			}
		},
		two_direction_only = true, flow_length_in_ticks = 360,
		collision_box = {{-1.2, -1.2}, {1.2, 1.2}}, selection_box = {{-1.5, -1.5}, {1.5, 1.5}},
		window_bounding_box = {{-1, -1}, {1, 1}}, pictures = {picture = tank_sprite("fluid-memory-unit.png")},
		corpse = "medium-remnants", flags = {"player-creation", "placeable-neutral", "not-rotatable"},
		placeable_by = {item = name, count = 1}, minable = {result = name, mining_time = 1},
		max_health = 1500, se_allow_in_space = true, not_inventory_moveable = true,
	},
	{
		type = "recipe", name = name, enabled = false,
		ingredients = {
			{type = "item", name = "storage-tank", amount = 2},
			{type = "item", name = "efficiency-module", amount = 2},
			{type = "item", name = "energy-shield-equipment", amount = 2},
		},
		results = {{type = "item", name = name, amount = 1}}, main_product = name,
	},
	{
		type = "technology", name = "fluid-memory-storage",
		icon = graphics .. "technology/fluid-memory-storage.png", icon_size = 128,
		effects = {{recipe = name, type = "unlock-recipe"}}, prerequisites = {"memory-unit"},
		unit = {count = 200, time = 30, ingredients = {
			{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}
		}},
	},
	parts.signal(name, 12, 0, 0, 0, 0),
}
