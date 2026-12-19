local item = require("prototypes.recipe.catalogue").item

-- The build supplies the costs of the early generators and the Obninsk reactor.
local function recipe(name, order, ingredients, sign, fields)
	local r = fields or {}
	r.type, r.name, r.main_product = "recipe", name, name
	r.group, r.subgroup, r.order = "yuoki-energy", r.subgroup or "y-boiler", order
	r.ingredients, r.results = ingredients, {item(name), sign}
	return r
end

local function panel(name, file, order, stack, weight)
	return {
		type = "item", name = name, place_result = name, stack_size = stack, weight = weight,
		icon = "__Yuoki__/graphics/" .. file, icon_size = 64,
		group = "yuoki-energy", subgroup = "y-energy-2", order = order,
	}
end

data:extend({
	recipe("y-stirling-solar-dish", "e-za", {}, nil, {enabled = true, subgroup = "y-energy-2"}),
	panel("y-stirling-solar-dish", "icons/stir-solar-dish-icon.png", "e-za", 50),
	recipe("y_alien_solar", "e-zb", {
		item("y_structure_element", 122), item("y-orange-stuff", 100), item("y-raw-fuelnium", 10),
		item("y-chip-1", 30), item("y_rwtechsign", 20),
	}, nil, {enabled = true, subgroup = "y-energy-2"}),
	panel("y_alien_solar", "entity/yi_alien_solar_icon.png", "zb", 24, 250 * kg),
	recipe("y_alien_solar2", "e-zc", {
		item("y_structure_element", 92), item("y-orange-stuff", 100), item("y-infused-uca2", 12),
		item("y-quantrinum", 4), item("y_rwtechsign", 30),
	}, nil, {enabled = true, subgroup = "y-energy-2"}),
	panel("y_alien_solar2", "entity/yi_alien_solar2_icon.png", "zc", 14),

	recipe("y-seg", "g-1", {}, item("y_rwtechsign"), {enabled = true}),
	recipe("y-meg-s", "g-2", {}, item("y_rwtechsign", 3), {
		enabled = true, icon_size = 64, icon = data.raw.item["y-meg-s"].icon,
	}),
	recipe("y-beg", "g-3", {
		item("y-basic-t2-mf", 4), item("y_structure_element", 24), item("y-chip-2", 7),
		item("y_blocked_capa", 8), item("y_rwtechsign", 3),
	}, nil, {enabled = true}),
	recipe("y-heg", "g-4", {
		item("y-basic-t2-mf", 6), item("y_structure_element", 32), item("y-chip-2", 12),
		item("y_blocked_capa", 14), item("y-bluegear", 8), item("y_rwtechsign", 12),
	}, nil, {enabled = true}),
	recipe("y-obninsk-reactor", "b-2", {}),
	recipe("y-obninsk-turbine", "s3", {
		item("y_structure_vessel", 34), item("y-basic-t2-mf", 12), item("yi_magnetron", 12),
		item("y-quantrinum", 3), item("y_rwtechsign", 75),
	}, item("ye_science_blue", 2)),
	recipe("y-notfall-generator-s2", "s1", {}, nil, {enabled = true}),
})
