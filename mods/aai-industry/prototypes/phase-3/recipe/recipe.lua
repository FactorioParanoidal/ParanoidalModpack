-- Legacy Angel recipes. Do not redirect these bills by guessing prefixed
-- names: modern Angels and the late Beta 8 layers have their own prices.
local raw = data.raw
local circuit = raw.item["basic-circuit-board"] and "basic-circuit-board" or "electronic-circuit"
local function set(name, ...)
  local recipe = raw.recipe[name]
  if not recipe then return end
  local ingredients = {...}
  for i, part in ipairs(ingredients) do
    if not raw.item[part[1]] then return end
    ingredients[i] = {type = "item", name = part[1], amount = part[2]}
  end
  recipe.ingredients = ingredients
end
set("burner-ore-crusher", {"stone-brick", 4}, {"iron-plate", 4}, {"motor", 1})
set("ore-crusher", {"stone-brick", 8}, {"iron-gear-wheel", 8}, {"electric-motor", 2}, {"burner-ore-crusher", 1})
set("ore-sorting-facility", {"stone-brick", 30}, {"iron-plate", 15}, {"electric-motor", 5})
set("ore-floatation-cell", {"steel-plate", 10}, {"stone-brick", 20}, {circuit, 10}, {"electric-motor", 5})
