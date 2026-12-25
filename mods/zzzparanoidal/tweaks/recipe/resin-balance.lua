-- Keep the Beta 8 cost and hand crafting only where a legacy wood route survives.
local bi_resin = data.raw.recipe["bi-resin-wood"]
if bi_resin then
  bi_resin.ingredients = { { type = "item", name = "wood", amount = 10 } }
end

local bob_resin = data.raw.recipe["bob-resin-wood"]
if bob_resin then
  local category = "crafting-handonly"
  if not data.raw["recipe-category"][category] then
    data:extend({ { type = "recipe-category", name = category } })
  end
  local character = data.raw.character and data.raw.character.character
  if character and character.crafting_categories then
    local categories, present = {}, false
    for i, current in ipairs(character.crafting_categories) do
      categories[i] = current
      if current == category then present = true end
    end
    if not present then
      categories[#categories + 1] = category
      character.crafting_categories = categories
    end
  end
  bobmods.lib.recipe.set_main_category(bob_resin, "crafting-handonly")
  bob_resin.ingredients = { { type = "item", name = "wood", amount = 1 } }
  bob_resin.energy_required = 4
end
