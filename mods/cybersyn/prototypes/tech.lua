--By Mami
combinator_recipe = flib.copy_prototype(data.raw.recipe["arithmetic-combinator"], COMBINATOR_NAME, true, "item")
combinator_recipe.icon = "__cybersyn__/graphics/icons/cybernetic-combinator.png"
combinator_recipe.icon_size = 64
combinator_recipe.enabled = false
combinator_recipe.subgroup = data.raw["recipe"]["train-stop"].subgroup

cybersyn_tech = flib.copy_prototype(data.raw.technology["automated-rail-transportation"], "cybersyn-train-network", true)

cybersyn_tech.icon = "__cybersyn__/graphics/icons/tech.png"
cybersyn_tech.icon_size = 256
cybersyn_tech.prerequisites = {
	"automated-rail-transportation",
	"circuit-network",
}
cybersyn_tech.effects = {
	{
		type = "unlock-recipe",
		recipe = COMBINATOR_NAME,
	},
}
-- A modified donor can be trigger-based or have a count formula. This
-- research has a finite cost of its own, regardless of the railway trigger.
cybersyn_tech.research_trigger = nil
cybersyn_tech.unit = {
	time = cybersyn_tech.unit and cybersyn_tech.unit.time or 30,
	count = 200,
	ingredients = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 } },
}
cybersyn_tech.order = "c-g-c"

if mods["pypostprocessing"] then
	cybersyn_tech.unit.ingredients[2] = nil
end

--Credit to modo-lv for submitting the following code
if mods["nullius"] then
	-- Enable recipe and place it just after regular station
	combinator_recipe.order = "nullius-eca"
	-- In Nullius, most combinators are tiny crafts
	combinator_recipe.categories = { "tiny-crafting" }
	combinator_recipe.always_show_made_in = true
	combinator_recipe.energy_required = 3
	combinator_recipe.ingredients = {
		{ type = "item", name = "arithmetic-combinator", amount = 2 },
		{ type = "item", name = "copper-cable", amount = 10 },
	}
	-- Enable technology
	cybersyn_tech.order = "nullius-" .. cybersyn_tech.order
	cybersyn_tech.unit = {
		count = 100,
		ingredients = {
			{ "nullius-geology-pack", 1 },
			{ "nullius-climatology-pack", 1 },
			{ "nullius-mechanical-pack", 1 },
			{
				"nullius-electrical-pack",
				1
			},
		},
		time = 25,
	}
	cybersyn_tech.prerequisites = { "nullius-checkpoint-optimization", "nullius-traffic-control" }
	cybersyn_tech.ignore_tech_cost_multiplier = true
end
