-- The liquid and gas engines burn their own fuel and run the same three modes as the solid engine.
local function recipe(name, category, file, seconds, ingredients, results, main_product)
	return {
		type = "recipe", name = name, categories = {category}, enabled = true, energy_required = seconds,
		ingredients = ingredients, results = results, main_product = main_product,
		icon_size = 64, icon = "__Yuoki__/engines/graphics/" .. file,
		order = "0", group = "yi_engines", subgroup = "yie-fluids",
	}
end

local function force(amount, temperature)
	return { type = "fluid", name = "y-mechanical-force", amount = amount, temperature = temperature }
end

local function reactor(name, fuel, amount, temperature)
	return recipe(name, "yrcat-mf1q", "gear_xtra.png", 2,
		{{type = "item", name = fuel, amount = 1}}, {force(amount, temperature)})
end

data:extend({
	-- Electric MF heater and steam overheater.
	recipe("ye_mf_mfheatmotor_m", "yrcat_mfheatmotor_m", "mf-1.png", 1, {}, {force(6, 150)}),
	recipe("ye_makesteam", "yrcat-heater", "steam.png", 1,
		{{ type = "fluid", name = "water", amount = 200, minimum_temperature = 15 }},
		{{ type = "fluid", name = "steam", amount = 280, temperature = 500 }}),
	recipe("ye_steam2mf", "yrcat_turbine", "mf-1.png", 1,
		{{ type = "fluid", name = "steam", amount = 560, minimum_temperature = 500 }},
		{force(22, 400), { type = "fluid", name = "water", amount = 180 }}, "y-mechanical-force"),
	recipe("ye_steam3mf", "yrcat_turbine", "mf-3.png", 1,
		{{ type = "fluid", name = "steam", amount = 800, minimum_temperature = 950 }},
		{force(60, 400), { type = "fluid", name = "steam", amount = 75, temperature = 265 }}, "y-mechanical-force"),

	reactor("y-mf1-q1", "y-infused-uca2", 60, 150),
	reactor("y-mf1-q2", "y-quantrinum", 100, 150),
	reactor("y-mf1-q3", "y-quantrinum-charge", 300, 400),

	-- Water cooling, lubricated and dry modes. One MF at 150 °C carries 840 kJ.
	recipe("y-mf1a1", "yrcat-mf1a", "gear_basic.png", 1,
		{{ type = "fluid", name = "water", amount = 20 }}, {force(3.5, 150)}),
	recipe("y-mf1a", "yrcat-mf1a", "gear_wet.png", 1,
		{{ type = "fluid", name = "water", amount = 20 }, { type = "fluid", name = "lubricant", amount = 0.5 }},
		{force(4, 150)}),
	recipe("y-mf1f", "yrcat-mf1a", "gear_basic.png", 1, {}, {force(3, 150)}),
})
