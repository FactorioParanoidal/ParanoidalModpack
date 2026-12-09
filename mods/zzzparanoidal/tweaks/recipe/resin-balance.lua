-- Keep the Beta 8 cost and hand crafting only where a legacy wood route survives.
local bi_resin = data.raw.recipe["bi-resin-wood"]
if bi_resin then
  bi_resin.ingredients = { { type = "item", name = "wood", amount = 10 } }
end

local bob_resin = data.raw.recipe["bob-resin-wood"]
if bob_resin then
  data:extend({ { type = "recipe-category", name = "crafting-handonly" } })
  local character = data.raw.character and data.raw.character.character
  if character and character.crafting_categories then
    table.insert(character.crafting_categories, "crafting-handonly")
  end
  bobmods.lib.recipe.set_main_category(bob_resin, "crafting-handonly")
  bob_resin.ingredients = { { type = "item", name = "wood", amount = 1 } }
  bob_resin.energy_required = 4
end
