data:extend({
	{
		type = "recipe",
		name = "y-sulfuric-acid",
		categories = {"yuoki-archaeology-wash"},
		energy_required = 4,
		ingredients = {
			{ type = "item", name = "y-toxic-dust", amount = 12 },
			{ type = "fluid", name = "water", amount = 20 },
		},
		results = { { type = "fluid", name = "sulfuric-acid", amount = 10 } },
		group = "yuoki",
		subgroup = "y-fluid",
		enabled = true,
		order = "c-d",
	},
})
