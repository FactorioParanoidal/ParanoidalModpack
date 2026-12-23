local energy = 10
local first = require("prototypes.nuclear.grades")[1]

data:extend(
{
	{
		type = "recipe",
		name = first.hexafluoride,
		energy_required = energy,
		enabled = false,
		categories = {"centrifuging"},
		ingredients = {
			{type = "item", name = "clowns-solid-uranium-hexafluoride", amount = 48}
		},--decent saving yo
		icons = table.deepcopy(data.raw.item[first.item].icons),
		crafting_machine_tint =
		{
			primary = {r = 0, g = 1, b = 0},
			secondary = {r = 0, g = 1, b = 0},
			tertiary = {r = 0, g = 1, b = 0},
		},
		subgroup = "clowns-uranium-centrifuging",
		order = "a[uranium]-c",
		main_product = "",
		results=
		{
			{type="item", name=first.item, amount=2},
			{type="item", name="uranium-238", amount=3},
			{type = "item", name = "angels-uranium-234", amount = 1, independent_probability = first.isotope_chance}
		},
		allow_decomposition = false
	},
}
)
