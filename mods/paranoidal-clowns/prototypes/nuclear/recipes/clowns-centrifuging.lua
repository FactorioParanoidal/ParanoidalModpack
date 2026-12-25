local grades = require("prototypes.nuclear.grades")
local function item(name, amount)
  return {type = "item", name = name, amount = amount}
end
local recipes = {}
local function add(name, order, time, input, results)
  local recipe = {
    type = "recipe", name = name, categories = {"centrifuging"},
    energy_required = time, enabled = false, allow_decomposition = false,
    subgroup = "clowns-uranium-centrifuging", order = order,
    ingredients = {input}, results = results,
  }
  recipes[#recipes + 1] = recipe
  return recipe
end
add("depleted-uranium-reprocessing", "a[uranium]-a", 5, item("uranium-238", 5), {item("uranium-ore", 10)})
-- Keep the original prototype registration order, independent of menu order.
for i = #grades, 2, -1 do
  local grade = grades[i]
  local recipe = add(grade.recipe, grade.recipe_order, 10, item(grade.ingredient, 5), {
    item(grade.item, 2), item(grade.ingredient, 1), item("uranium-238", 2),
  })
  if grade.item == "uranium-235" then
    recipe.icon, recipe.icon_size = "__base__/graphics/icons/uranium-235.png", 64
  else
    recipe.icons = table.deepcopy(data.raw.item[grade.item].icons)
  end
end
local first = grades[1]
local ore = add(first.recipe, first.recipe_order, 10, item("uranium-ore", 60), {
  item(first.item, 2), item("uranium-238", 4),
  {type = "item", name = "angels-uranium-234", amount = 1, independent_probability = first.isotope_chance},
})
ore.icons = {
  {icon = first.icon .. "-uranium.png", icon_size = 32},
  {icon = "__base__/graphics/icons/uranium-ore.png", icon_size = 64, scale = 0.3, shift = {-10, -10}},
}
data:extend(recipes)
