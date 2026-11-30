local shared = require("nane.shared")

-- Her recipe uses Bob's basic circuit board in the Paranoidal build.
local recipe = data.raw.recipe[shared.item]
if recipe and data.raw.item["bob-basic-circuit-board"] then
  for _, ingredient in pairs(recipe.ingredients) do
    if ingredient.name == "electronic-circuit" then
      ingredient.name = "bob-basic-circuit-board"
    end
  end
end
