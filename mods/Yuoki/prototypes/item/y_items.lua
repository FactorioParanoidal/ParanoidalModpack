data:extend({
	{
		type = "item", name = "y-mixed-fuel",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/mix_fuel_icon.png",
		group = "yuoki", subgroup = "y-fuel", stack_size = 400,
	},
	{
		type = "item", name = "y-mixed-fuel-loaded",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/mix_fuel_load_icon.png",
		group = "yuoki", subgroup = "y-fuel", stack_size = 250,
		fuel_categories = {"chemical"}, fuel_value = "40MJ",
	},
	{
		type = "item", name = "y-c_mud",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/c_mud_icon.png",
		group = "yuoki", subgroup = "yuoki-archaeology", stack_size = 500, weight = 2 * kg,
	},
	{
		type = "item", name = "y-dry_mud",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/dry_mud_icon_64.png",
		group = "yuoki", subgroup = "yuoki-formpress", stack_size = 500, weight = 2 * kg,
	},
	{
		type = "item", name = "y-toxic-dust",
		icon_size = 64, icon = "__Yuoki__/graphics/icons/toxic-dust_icon.png",
		group = "yuoki", subgroup = "yuoki-formpress", stack_size = 1000, weight = kg,
	},
})
