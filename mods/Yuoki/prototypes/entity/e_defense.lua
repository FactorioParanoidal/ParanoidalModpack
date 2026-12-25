local graphics = require("prototypes.entity.turret-graphics")

local fortress = {
	type = "electric-turret", name = "y-weapon-ztt",
	icon_size = 64, icon = "__Yuoki__/graphics/entity/defense/zzt-icon.png",
	flags = { "placeable-player", "placeable-enemy", "player-creation" },
	minable = { mining_time = 0.5, result = "y-weapon-ztt" }, max_health = 6000, corpse = "small-remnants",
	collision_box = {{-1.4, -1.4}, {1.4, 1.4}}, selection_box = {{-1.4, -1.4}, {1.4, 1.4}},
	rotation_speed = 0.01, preparing_speed = 0.05, folding_speed = 0.05, dying_explosion = "medium-explosion",
	resistances = {
		{ type = "physical", decrease = 5, percent = 60 },
		{ type = "explosion", decrease = 5, percent = 60 },
		{ type = "fire", percent = 50 },
	},
	energy_source = {
		type = "electric", buffer_capacity = "50MJ", input_flow_limit = "12.5MW",
		drain = "500kW", usage_priority = "primary-input",
	},
	attack_parameters = {
		type = "projectile", damage_modifier = 4, ammo_category = "laser", cooldown = 5, damage = 3,
		projectile_center = {0, 0}, projectile_creation_distance = 0.75, range = 38,
		sound = {{ filename = "__base__/sound/fight/laser-1.ogg", volume = 0.1 }},
		ammo_type = {
			type = "projectile", category = "laser", energy_consumption = "500kJ",
			action = {{
				type = "direct",
				action_delivery = {{ type = "projectile", projectile = "cyan-laser", starting_speed = 0.9 }},
			}},
		},
	},
	order = "a", call_for_help_radius = 40,
}

data:extend({graphics.apply(fortress, "zzt-place.png", "zzt-sheet.png", 160, 8, 0.31, -0.75, 1)})
