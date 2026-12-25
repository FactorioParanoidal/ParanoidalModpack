-- Beta 8 normal: цены и выход ранней электронной цепочки.
-- Категории, продуктивность, графика и характеристики машин остаются 2.0.
local ingredients = {
	["transport-belt"] = {
		{ type = "item", name = "bob-tin-plate", amount = 2 },
		{ type = "item", name = "motor", amount = 1 },
		{ type = "item", name = "bob-basic-transport-belt", amount = 2 },
	},
	["inserter"] = {
		{ type = "item", name = "burner-inserter", amount = 1 },
		{ type = "item", name = "bob-basic-circuit-board", amount = 2 },
		{ type = "item", name = "electric-motor", amount = 2 },
	},
	["burner-inserter"] = {
		{ type = "item", name = "iron-plate", amount = 5 },
		{ type = "item", name = "motor", amount = 1 },
	},
	["repair-pack"] = {
		{ type = "item", name = "iron-gear-wheel", amount = 2 },
		{ type = "item", name = "bob-basic-circuit-board", amount = 1 },
	},
	["bob-basic-electronic-components"] = {
		{ type = "item", name = "bob-tinned-copper-cable", amount = 1 },
		{ type = "item", name = "angels-solid-carbon", amount = 1 },
	},
	["bob-basic-circuit-board"] = {
		{ type = "item", name = "bob-wooden-board", amount = 1 },
		{ type = "item", name = "copper-cable", amount = 3 },
		{ type = "item", name = "condensator", amount = 2 },
	},
	["burner-lab"] = {
		{ type = "item", name = "motor", amount = 10 },
		{ type = "item", name = "copper-plate", amount = 50 },
		{ type = "item", name = "stone-brick", amount = 10 },
	},
	["burner-assembling-machine"] = {
		{ type = "item", name = "iron-plate", amount = 24 },
		{ type = "item", name = "stone-brick", amount = 10 },
		{ type = "item", name = "motor", amount = 4 },
	},
}
local bill = require("tweaks.recipe.fixed-bill")
local lab_recipe
for name, list in pairs(ingredients) do
	local spec = { ingredients = list }
	if name == "burner-lab" or name == "burner-assembling-machine" then spec.time = 5 end
	if name == "transport-belt" then spec.results = { { type = "item", name = name, amount = 1 } } end
	local recipe = bill.apply(name, spec)
	if name == "burner-lab" then lab_recipe = recipe end
end
-- Rebuild just the refund derived from the replaced burner-lab cost.
local industries = angelsmods and angelsmods.industries
local lab = (data.raw.lab or {})["burner-lab"]
if industries and industries.components and industries.return_ingredients and lab and lab.minable and lab_recipe then
	local minable = table.deepcopy(lab.minable)
	minable.results = table.deepcopy(lab_recipe.ingredients)
	minable.result, minable.count = nil, nil
	lab.minable = minable
end
bill.apply("motor", {time = 1})
bill.apply("electric-motor", {time = 1.5})
for _, name in ipairs({ "motor", "electric-motor", "copper-cable", "burner-lab" }) do
	if data.raw.recipe[name] then data.raw.recipe[name].enabled = true end
end
bill.apply("bob-wooden-board", {results = { { type = "item", name = "bob-wooden-board", amount = 2 } }})
-- Видимый аналог electronic-circuit Beta 8; скрытый stone-tablet рецепт не трогаем.
if data.raw.recipe["electronic-circuit-wood"] then data.raw.recipe["electronic-circuit-wood"].order = nil end
