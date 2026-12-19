-- paranoidal/defense supplies ingredients from the build's turret and wall chains.
local function recipe(name, time, order, subgroup)
	return {
		type = "recipe", name = name, enabled = true, energy_required = time,
		results = {{ type = "item", name = name, amount = 1 }}, main_product = name,
		subgroup = subgroup, order = order,
	}
end

local wall = recipe("y-wall-forcefield", 3, "w-d", "y_defense_walls")
wall.icon_size, wall.icon = 64, data.raw.item[wall.name].icon
wall.results[2] = { type = "item", name = "y_rwtechsign", amount = 1 }

data:extend({
	wall,
	recipe("y_turret_laser22f12", 4, "t-c"),
	recipe("y_turret_gun2f12", 4, "t-a"),
	recipe("y_turret_gun1f12", 4, "t-b"),
	recipe("y-weapon-ztt", 3, "t-d", "y-defense"),
})
