local graphics = require("prototypes.entity.turret-graphics")

local function turret(kind, name, icon, decrease, percent)
	return {
		type = kind, name = name, icon_size = 64, icon = "__Yuoki__/graphics/entity/defense/" .. icon,
		flags = {"placeable-player", "player-creation"}, minable = { mining_time = 0.5, result = name },
		corpse = "small-remnants", dying_explosion = "medium-explosion", call_for_help_radius = 40,
		collision_box = {{-0.7, -0.7}, {0.7, 0.7}}, selection_box = {{-1, -1}, {1, 1}},
		resistances = {
			{ type = "physical", decrease = decrease, percent = percent },
			{ type = "explosion", decrease = decrease, percent = percent },
			{ type = "fire", percent = 50 },
		},
	}
end

local laser = turret("electric-turret", "y_turret_laser22f12", "laser22b_icon.png", 5, 60)
laser.flags = { "placeable-player", "placeable-enemy", "player-creation" }
laser.order, laser.max_health = "a", 1400
laser.rotation_speed, laser.preparing_speed, laser.folding_speed = 0.01, 0.05, 0.05
laser.energy_source = {
	type = "electric", buffer_capacity = "20MJ", input_flow_limit = "3125kW", drain = "100kW", usage_priority = "primary-input",
}
laser.attack_parameters = {
	type = "beam", cooldown = 12, range = 33, source_direction_count = 64, source_offset = {0, -3.423489 / 4},
	damage_modifier = 5, ammo_category = "laser",
	ammo_type = {
		energy_consumption = "800kJ",
		action = {
			type = "direct",
			action_delivery = {
				type = "beam", beam = "laser-beam", max_length = 33, duration = 12, source_offset = {0, -1.31439},
			},
		},
	},
}

local function gun(name, icon, resistance, category)
	local t = turret("ammo-turret", name, icon, 4, resistance)
	t.preparing_speed, t.folding_speed = 0.08, 0.08
	t.attack_parameters = {
		type = "projectile", ammo_category = category, projectile_center = {0, 0}, projectile_creation_distance = 1.4,
		shell_particle = {
			name = "shell-particle", direction_deviation = 0.1, speed = 0.1, speed_deviation = 0.03,
			center = {0, 0.6}, creation_distance = 0.6, starting_frame_speed = 0.2, starting_frame_speed_deviation = 0.1,
		},
		sound = {{filename = "__Yuoki__/sounds/railgun.ogg", volume = 0.3}},
	}
	return t
end

-- Damage, range, cooldown and durability are assigned by paranoidal/defense.
local cannon = gun("y_turret_gun1f12", "gun_1_icon.png", 50, "cannon-shell")
cannon.rotation_speed, cannon.inventory_size, cannon.automated_ammo_count = 0.015, 1, 20
cannon.circuit_wire_max_distance = 7.5
local rapid = gun("y_turret_gun2f12", "gun2_icon.png", 70, "bullet")
rapid.rotation_speed, rapid.inventory_size, rapid.automated_ammo_count = 0.020, 3, 30

data:extend({
	graphics.apply(laser, "laser22b_place.png", "laser22b_sheet.png", 128, 16, 0.5, -0.72),
	graphics.apply(cannon, "gun_1_place.png", "gun_1_sheet.png", 128, 8, 0, -0.94),
	graphics.apply(rapid, "gun2_place.png", "gun2_sheet.png", 128, 8, 0.25, -0.94),
})
