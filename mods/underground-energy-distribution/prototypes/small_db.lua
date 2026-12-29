require("prototypes.board")({
	name = "ued-small-db",
	base = "medium-electric-pole",
	icon = "md-icon.png",
	pole = "md-pole.png",
	scale = 0.122,
	tiles = 1,
	supply_area_distance = 3.5,
	maximum_wire_distance = 9,
	fast_replaceable_group = "electric-pole",
	order = "a[energy]-b[medium-electric-pole]-b[ued-small-db]",
	ingredients = {
		{type = "item", name = "medium-electric-pole", amount = 1},
		{type = "item", name = "electronic-circuit", amount = 2},
		{type = "item", name = "copper-plate", amount = 10},
		{type = "item", name = "steel-plate", amount = 5},
	},
})
