require("prototypes.board")({
	name = "ued-large-db",
	base = "substation",
	icon = "sb-icon.png",
	pole = "sb-pole.png",
	scale = 0.3495,
	tiles = 3,
	supply_area_distance = 7.5,
	maximum_wire_distance = 18,
	fast_replaceable_group = nil,
	order = "a[energy]-d[substation]-b[ued-large-db]",
	-- data-final-fixes.lua adds Paranoidal's intermediate-structure-components.
	ingredients = {
		{type = "item", name = "substation", amount = 1},
		{type = "item", name = "copper-plate", amount = 20},
		{type = "item", name = "steel-plate", amount = 5},
	},
})
