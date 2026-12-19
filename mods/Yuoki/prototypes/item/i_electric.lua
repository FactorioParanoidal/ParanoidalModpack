local function part(name, file, subgroup, order, fields)
	local p = fields or {}
	p.type, p.name, p.stack_size = "item", name, 250
	p.icon, p.icon_size = "__Yuoki__/graphics/icons/" .. file, p.icon_size or 64
	p.subgroup, p.order = subgroup, order
	return p
end

local function accumulator(name, file, order, stack, weight)
	local p = part(name, file, "y-energy-2", order)
	p.place_result, p.stack_size, p.weight = name, stack, weight
	return p
end

data:extend({
	part("y_chip_plate", "chip_plate_base_icon.png", "y_parts_e", "a-0", {weight = 2 * kg}),
	part("y_dotzetron", "dot-zetron_64.png", "y-parts", "a-0"),
	part("y-battery-single-use1", "battery_2.png", "y-electric", "a-1"),
	part("y-battery-single-use2", "battery_1.png", "y-electric", "a-2", {fuel_categories = {"chemical"}, fuel_value = "18MJ"}),
	part("y-battery-single-use3", "battery_3.png", "y-electric", "a-3", {fuel_categories = {"chemical"}, fuel_value = "38MJ"}),
	part("y_blocked_capa", "scd-icon.png", "y-electric", "a-4", {icon_size = 96}),
	{
		type = "item", name = "y-substation-h", place_result = "y-substation-h",
		icon = "__Yuoki__/graphics/entity/substation-h-icon.png", icon_size = 64, stack_size = 24,
		subgroup = "y-lamps", order = "a[energy]-d[substation]-2", weight = 200 * kg,
	},
	accumulator("y-accumulator-b-tx", "aqe-icon.png", "ac-5", 25),
	accumulator("y-accumulator-crystal-m", "accu_crystal-m-icon.png", "ac-6", 25, 40 * kg),
	accumulator("y_compensator_25", "compensator25-icon.png", "ac-8", 15),
})
