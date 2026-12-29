-- Builds a 2.1 recipe from compact Beta 8 data: ingredients {name, amount[, "fluid"]}.
return function(spec)
  local ingredients = {}
  if spec.upgrade_from then
    ingredients[1] = {type = "item", name = spec.upgrade_from, amount = 1}
  end
  for _, ingredient in ipairs(spec.ingredients) do
    ingredients[#ingredients + 1] = {type = ingredient[3] or "item", name = ingredient[1], amount = ingredient[2]}
  end
  return {
    type = "recipe",
    name = spec.name,
    categories = {spec.category or "crafting"},  -- Factorio 2.1: no category = crafting
    enabled = false,
    energy_required = spec.time,
    ingredients = ingredients,
    results = {{type = "item", name = spec.result or spec.name, amount = spec.count or 1}}
  }
end
