-- Yuoki Engines agricultural fluids (fMT-Export © YT).
data:extend({
	{
		type = "fluid", name = "ye_blood", icon_size = 64, icon = "__Yuoki__/engines/graphics/blood.png",
		default_temperature = 6, max_temperature = 42, heat_capacity = "100J",
		base_color = { r = 1, g = 0.7, b = 0.7 }, flow_color = { r = 1, g = 0.8, b = 0.8 },
		order = "a", subgroup = "yie_agroproducts",
	},
	{
		type = "fluid", name = "ye_cornoil", icon_size = 64, icon = "__Yuoki__/engines/graphics/steam-low.png",
		default_temperature = 25, max_temperature = 90, heat_capacity = "2kJ",
		base_color = { r = 0.5, g = 0.5, b = 0.8 }, flow_color = { r = 0.5, g = 0.6, b = 0.7 },
		order = "a-a", subgroup = "yie_agroproducts",
	},
	{
		type = "fluid", name = "ye_slurry", icon_size = 64, icon = "__Yuoki__/engines/graphics/slurry.png",
		default_temperature = 20, max_temperature = 40, heat_capacity = "0.5kJ",
		base_color = { r = 0.5, g = 0.35, b = 0.1 }, flow_color = { r = 0.55, g = 0.4, b = 0.15 },
		order = "a", subgroup = "yie_agroproducts",
	},
})
