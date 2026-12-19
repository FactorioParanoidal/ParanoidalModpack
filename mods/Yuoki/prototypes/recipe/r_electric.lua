-- Component and machine costs not specified here are supplied by paranoidal/ingredients.
local item = require("prototypes.recipe.catalogue").item
local function recipe(name, seconds, order, subgroup, amount, fields)
	local r = fields or {}
	r.type, r.name, r.enabled = "recipe", name, true
	r.energy_required, r.order, r.subgroup = seconds, order, subgroup
	r.ingredients = r.ingredients or {}
	r.results, r.main_product = {item(name, amount)}, name
	if r.sign then
		r.results[2] = r.sign
		r.sign = nil
	end
	return r
end

data:extend({
	recipe("y-conductive-coil-1", 3, "p-w-b", "y_parts_e", 3),
	recipe("y_dotzetron", 4, "p-c-6", "y_parts_e", 3),
	recipe("y_chip_plate", 2, "p-c-0", "y_parts_e", 1),
	recipe("y-chip-1", 3, "p-c-a", "y_parts_e", 2),
	recipe("y-chip-2", 3, "p-c-b", "y_parts_e", 1, {
		icon = "__Yuoki__/graphics/icons/chip2-icon.png", icon_size = 96, sign = item("y_rwtechsign"),
	}),
	recipe("yi_magnetron", 1.5, "p-c-b", "y_parts_e", 1, {
		icon = "__Yuoki__/graphics/icons/magnetron_icon.png", icon_size = 64, sign = item("y_rwtechsign"),
	}),
	recipe("y-battery-single-use1", 2, "p-b-a", nil, 3, {
		ingredients = {item("y-crush-yres2", 5), item("y-coal-dust", 2), item("iron-plate")},
	}),
	recipe("y-battery-single-use2", 4, "p-b-b", nil, 4, {ingredients = {item("y-battery-single-use1", 4)}}),
	recipe("y-battery-single-use3", 2, "p-b-c", "y-electric", 1, {
		icon = "__Yuoki__/graphics/icons/battery_3.png", icon_size = 64,
		ingredients = {item("y-battery-single-use2", 3), item("y-conductive-wire-1")},
	}),
	recipe("y_blocked_capa", 2, "p-b-d", "y-electric", 1, {
		icon = "__Yuoki__/graphics/icons/scd-icon.png", icon_size = 96, sign = item("y_rwtechsign"),
	}),
	recipe("y-substation-h", 3, "e-e-b", "y-electric", 1),
	recipe("y-accumulator-b-tx", 12, "ac-5", "y-energy-2", 1, {
		categories = {"yuoki-wonder"}, sign = item("ye_science_blue", 3),
		ingredients = {
			item("y_structure_element", 8), item("y-chip-2", 4), item("y-raw-fuelnium", 10),
			item("y-quantrinum", 2), item("y-infused-uca2", 2), item("y_rwtechsign", 10),
		},
	}),
	recipe("y-accumulator-crystal-m", 20, "ac-6", "y-energy-2", 1, {
		categories = {"yuoki-wonder"}, sign = item("ye_science_blue", 5),
		ingredients = {
			item("y_structure_element", 12), item("y_quantrinum_infused", 2), item("y_crystal2_combined", 20),
			item("y_compensator_25"), item("y_rwtechsign", 50),
		},
	}),
	recipe("y_compensator_25", 5, "ac-8", "y-energy-2", 1),
})
