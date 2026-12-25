local catalog = require("prototypes.recipe.families")
local item = catalog.item
local recipes = {}
local function intermediate(name, time, inputs, amount, category)
  recipes[#recipes + 1] = {
    type = "recipe", name = name, enabled = false, energy_required = time,
    ingredients = inputs, results = {item(name, amount or 1)}, allow_productivity = true,
    categories = category and {category} or nil,
  }
end

intermediate("bob-module-case", 10, {item("plastic-bar", 2), item("steel-plate", 1)})
intermediate("bob-module-contact", 5, {item("copper-plate", 1), item("copper-cable", 5)}, 5)
intermediate("bob-module-circuit-board", 10, {item("copper-plate", 3), item("plastic-bar", 3)}, 1, "crafting-with-fluid")
for grade, name in ipairs(catalog.boards) do
  intermediate(name, 5 * (grade + 1), {
    item("copper-plate", grade == 3 and 8 or 4), item("plastic-bar", 4), item("bob-module-contact", 4 * (grade + 1)),
  }, 1, "crafting-with-fluid")
end

for _, family in ipairs(catalog.families) do
  local processors = family.processors
  intermediate(processors[1], 5, {
    item(catalog.boards[1], 1), item("electronic-circuit", 2), item("advanced-circuit", 2),
  })
  intermediate(processors[2], 7.5, {
    item(catalog.boards[2], 1), item("advanced-circuit", 2), item("processing-unit", 2),
  })
  intermediate(processors[3], 10, {item(catalog.boards[3], 1), item("processing-unit", 4)})
end
data:extend(recipes)
