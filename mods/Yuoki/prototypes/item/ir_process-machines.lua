-- The build supplies the ingredient lists in paranoidal/ingredients before data.lua ends.
local function recipe(name, subgroup, order)
	return {
		type = "recipe", name = name, main_product = name, enabled = true,
		results = {{ type = "item", name = name, amount = 1 }}, subgroup = subgroup, order = order,
	}
end

local function item(name, subgroup, order, stack_size, weight)
	local machine = data.raw["assembling-machine"][name]
	return {
		type = "item", name = name, place_result = name, stack_size = stack_size,
		icon_size = machine.icon_size, icon = machine.icon, subgroup = subgroup, order = order, weight = weight,
	}
end

local constructor = recipe("y-atomic-constructor", "y_line1b", "a1")
constructor.icon = data.raw["assembling-machine"][constructor.name].icon
constructor.icon_size = 64
constructor.results[2] = { type = "item", name = "y_rwtechsign", amount = 1 }

data:extend({
	recipe("y-dirtwasher", "y_line1", "f"),
	recipe("y-underground-drill", "y_line1", "c"),
	constructor,
	recipe("y-atomic-quantum-composer", "y_line1b", "a2"),
	recipe("y-alien-infuser", "y_line1b", "a3"),
	item("y-dirtwasher", "y_line1", "f", 20),
	item("y-underground-drill", "y_line1", "c", 20),
	item("y-atomic-quantum-composer", "y_line1b", nil, 10, 100 * kg),
	item("y-atomic-constructor", "y_line1b", "a1", 10),
	item("y-alien-infuser", "y_line1b", "a3", 5),
})
