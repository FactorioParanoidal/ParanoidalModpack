local name = "cybersyn-network-status"
local icons = {
	{ icon = "__base__/graphics/icons/constant-combinator.png", icon_size = 64, tint = { 0.65, 0.9, 1 } },
	{ icon = "__base__/graphics/icons/locomotive.png", icon_size = 64, scale = 0.25, shift = { 8, 8 } },
}

local entity = flib.copy_prototype(data.raw["constant-combinator"]["constant-combinator"], name)
entity.icon, entity.icons = nil, icons
entity.fast_replaceable_group = nil
entity.next_upgrade = nil
for _, sprite in pairs(entity.sprites) do
	sprite.layers[1].tint = { 0.65, 0.9, 1 }
end

local item = flib.copy_prototype(data.raw.item["constant-combinator"], name)
item.icon, item.icons = nil, icons
item.order = "c[combinators]-d[constant-combinator]-c[cybersyn-network-status]"

local recipe = {
	type = "recipe",
	name = name,
	enabled = false,
	ingredients = {
		{ type = "item", name = "constant-combinator", amount = 1 },
		{ type = "item", name = "advanced-circuit", amount = 2 },
	},
	results = { { type = "item", name = name, amount = 1 } },
}

local technology = {
	type = "technology",
	name = name,
	icons = {
		{ icon = "__base__/graphics/technology/advanced-combinators.png", icon_size = 256 },
		{ icon = "__base__/graphics/icons/locomotive.png", icon_size = 64, scale = 1, shift = { 32, 32 } },
	},
	prerequisites = { "cybersyn-train-network", "advanced-combinators" },
	effects = { { type = "unlock-recipe", recipe = name } },
	unit = {
		count = 100,
		time = 30,
		ingredients = {
			{ "automation-science-pack", 1 },
			{ "logistic-science-pack", 1 },
			{ "chemical-science-pack", 1 },
		},
	},
}

data:extend({ entity, item, recipe, technology })
