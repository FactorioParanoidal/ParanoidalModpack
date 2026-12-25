local function turret(name, file, weight)
	return {
		type = "item", name = name, place_result = name, icon_size = 64,
		icon = "__Yuoki__/graphics/entity/defense/" .. file,
		subgroup = "y-defense", order = "b[turret]-c[gun-turret]", stack_size = 50, weight = weight,
	}
end

data:extend({
	{
		type = "item", name = "y-wall-forcefield", place_result = "y-wall-forcefield",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/wall-forcefield-icon.png",
		group = "yuoki", order = "a[wall]-a[wall]-c", subgroup = "y_defense_walls", stack_size = 100,
	},
	turret("y_turret_gun1f12", "gun_1_icon.png", 20 * kg),
	turret("y_turret_gun2f12", "gun2_icon.png"),
	turret("y_turret_laser22f12", "laser22b_icon.png", 20 * kg),
	turret("y-weapon-ztt", "zzt-icon.png"),
})
