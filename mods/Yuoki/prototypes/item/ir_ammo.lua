-- Yuoki supplies only the capsules for the plasma and flame turrets.
local function gunshot()
	return { type = "create-explosion", entity_name = "explosion-gunshot" }
end

data:extend({
	{ type = "ammo-category", name = "plasma" },
	{
		type = "recipe", name = "y_ammo_case", categories = {"yuoki-formpress"},
		enabled = true, energy_required = 2,
		ingredients = {
			{ type = "item", name = "y-pure-iron", amount = 1 },
			{ type = "item", name = "y-refined-yres2", amount = 1 },
		},
		results = {{ type = "item", name = "y_ammo_case", amount = 6 }},
		main_product = "y_ammo_case", subgroup = "y-ammo", order = "a2",
	},
	{
		type = "recipe", name = "y_ammo_plasma",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/ammo_plasma_64.png",
		enabled = true, energy_required = 4,
		ingredients = {
			{ type = "item", name = "y_ammo_case", amount = 4 },
			{ type = "item", name = "y-raw-fuelnium", amount = 1 },
		},
		results = {
			{ type = "item", name = "y_ammo_plasma", amount = 8 },
			{ type = "item", name = "y_rwtechsign", amount = 1 },
		},
		main_product = "y_ammo_plasma", subgroup = "y-ammo", order = "h1",
	},
	{
		type = "recipe", name = "y_ammo_flame", enabled = true, energy_required = 4,
		ingredients = {
			{ type = "item", name = "y_ammo_case", amount = 1 },
			{ type = "item", name = "y-toxic-dust", amount = 10 },
			{ type = "item", name = "y-c_mud", amount = 10 },
			{ type = "item", name = "y-richdust", amount = 2 },
		},
		results = {
			{ type = "item", name = "y_ammo_flame", amount = 8 },
			{ type = "item", name = "ypfw_trader_sign", amount = 1 },
		},
		main_product = "y_ammo_flame", subgroup = "y-ammo", order = "h2",
	},
	{
		type = "item", name = "y_ammo_case",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/ammo_kapsel_64.png",
		group = "yuoki", subgroup = "y-ammo", order = "a2", stack_size = 250,
	},
	{
		type = "ammo", name = "y_ammo_plasma",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/ammo_plasma_64.png",
		ammo_category = "plasma",
		ammo_type = {
			target_type = "direction", source_effects = gunshot(),
			action = {
				type = "direct",
				action_delivery = {
					type = "projectile", projectile = "green-plasma",
					starting_speed = 1, direction_deviation = 0.3, range_deviation = 0.3,
					source_effects = gunshot(),
					target_effects = {
						{ type = "create-entity", entity_name = "explosion-hit" },
						{ type = "damage", damage = { amount = 90, type = "plasma" } },
						{ type = "damage", damage = { amount = 20, type = "fire" } },
						{ type = "damage", damage = { amount = 10, type = "poison" } },
					},
				},
			},
		},
		magazine_size = 100, subgroup = "y-ammo", order = "h1", stack_size = 200,
	},
	{
		type = "ammo", name = "y_ammo_flame",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/capsule_fire.png",
		ammo_category = "flamethrower",
		ammo_type = {
			target_type = "direction",
			action = {
				type = "direct",
				action_delivery = {
					type = "stream", stream = "handheld-flamethrower-fire-stream", max_length = 15, duration = 160,
				},
			},
		},
		magazine_size = 200, subgroup = "y-ammo", order = "h2", stack_size = 200,
	},
})
