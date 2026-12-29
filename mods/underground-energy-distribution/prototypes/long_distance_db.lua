require("prototypes.board")({
	name = "ued-long-distance-db",
	base = "big-electric-pole",
	icon = "bg-icon.png",
	pole = "bg-pole.png",
	scale = 0.23,
	tiles = 2,
	supply_area_distance = 2,
	maximum_wire_distance = 30,
	fast_replaceable_group = nil,
	order = "a[energy]-c[big-electric-pole]-b[ued-long-distance-db]",
	ingredients = {
		{type = "item", name = "big-electric-pole", amount = 1},
		{type = "item", name = "electronic-circuit", amount = 5},
		{type = "item", name = "copper-plate", amount = 15},
		{type = "item", name = "steel-plate", amount = 5},
	},
})
