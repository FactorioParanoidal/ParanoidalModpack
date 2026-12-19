local function generator(name, icon, order, stack)
	return {
		type = "item", name = name, place_result = name, stack_size = stack,
		icon_size = 64, icon = "__Yuoki__/graphics/" .. icon,
		group = "yuoki-energy", subgroup = "y-boiler", order = order,
	}
end

data:extend({
	generator("y-obninsk-reactor", "icons/obninsk-reactor-icon.png", "b[steam-power]-a4", 5),
	generator("y-obninsk-turbine", "icons/rensuir-turbine_icon.png", "s3", 5),
	generator("y-notfall-generator-s2", "entity/energy-t2/lt-v2p-icon.png", "s1", 25),
	generator("y-seg", "entity/energy-t2/seg-s_icon.png", "g1", 15),
	generator("y-seg-p", "entity/energy-t2/seg-p_icon.png", "g2", 15),
	generator("y-meg-s", "entity/energy-t2/meg-s-icon.png", "g3", 15),
	generator("y-beg", "entity/energy-t2/beg_icon.png", "g4", 15),
	generator("y-heg", "entity/energy-t2/heg-icon.png", "g5", 15),
})
