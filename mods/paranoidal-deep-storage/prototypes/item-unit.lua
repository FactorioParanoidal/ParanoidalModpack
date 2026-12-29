local parts = require "prototypes.unit-parts"
local name = "memory-unit"
local graphics = "__paranoidal-deep-storage__/graphics/"

data:extend {
	parts.item(name, 10, "c[memory-units]-a[memory-unit]"),
	parts.packed(name, "c[memory-units]-a[memory-unit-with-tags]"),
	{
		type = "container", name = name,
		icon = graphics .. "icon/memory-unit.png", icon_size = 64,
		inventory_size = 300, quality_affects_inventory_size = false,
		inventory_type = "with_filters_and_bar", enable_inventory_bar = false,
		not_inventory_moveable = true, se_allow_in_space = true,
		picture = {
			filename = graphics .. "entity/hr-memory-unit.png", height = 512, width = 512,
			priority = "high", scale = 0.5, shift = {0.59375, 0}
		},
		max_health = 3000, minable = {mining_time = 1, result = name}, corpse = "big-remnants",
		close_sound = {filename = "__base__/sound/metallic-chest-close.ogg", volume = 0.9},
		open_sound = {filename = "__base__/sound/metallic-chest-open.ogg", volume = 0.6},
		selection_box = {{-3, -3}, {3, 3}}, collision_box = {{-2.7, -2.7}, {2.7, 2.7}},
		flags = {"placeable-neutral", "player-creation", "not-rotatable"},
	},
	{
		type = "recipe", name = name, enabled = false,
		ingredients = {
			{type = "item", name = "steel-chest", amount = 4},
			{type = "item", name = "energy-shield-equipment", amount = 4},
			{type = "item", name = "efficiency-module", amount = 16}
		},
		results = {{type = "item", name = name, amount = 1}},
	},
	{
		type = "technology", name = name,
		icon = graphics .. "technology/memory-unit.png", icon_size = 128,
		effects = {{recipe = name, type = "unlock-recipe"}},
		prerequisites = {"energy-shield-equipment", "efficiency-module", "chemical-science-pack"},
		unit = {count = 200, time = 30, ingredients = {
			{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}
		}},
	},
	{
		type = "technology", name = "pds-quality-optimization",
		icons = {
			{icon = graphics .. "technology/memory-unit.png", icon_size = 128},
			{icon = "__core__/graphics/icons/any-quality.png", icon_size = 64, scale = 1.10, shift = {26, 26}},
		},
		prerequisites = {name},
		unit = {count = 300, time = 30, ingredients = {
			{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}
		}},
		effects = {{type = "nothing", effect_description = {"pds-quality.effect"}}},
		order = "e-a-y[pds-quality]",
	},
	parts.power(name, 2.7),
	parts.signal(name, 9, 0.25, -0.15, -0.15, 0.1),
	-- Compatibility for old saves with a dummy inventory window still open.
	{
		type = "item-with-inventory", name = "blank-gui-item",
		inventory_size = 1, item_filters = {"blank-gui-item"}, stack_size = 1,
		icon = "__core__/graphics/empty.png", icon_size = 1, localised_name = "",
		flags = {"not-stackable"}, hidden = true,
	},
	{type = "sprite", name = "bulk-insert", filename = graphics .. "icon/insert.png", size = {100, 100}, flags = {"gui-icon"}},
	{type = "sprite", name = "bulk-extract", filename = graphics .. "icon/extract.png", size = {100, 100}, flags = {"gui-icon"}},
}
