local catalog = require("prototypes.recipe.families")
local item, count = catalog.item, catalog.electronics

-- Only the bill and time of an existing Base/Quality recipe belong to Bob.
-- Each new tier gets its own inputs and single matching product.
local function bill(family, tier)
  if tier == 1 then
    return {
      item("electronic-circuit", count), item("bob-module-case", 1),
      item("bob-module-circuit-board", 1), item("bob-module-contact", 5),
    }
  end
  local result = {
    item(family.modules[tier - 1], 1),
    item(family.processors[math.min(tier - 1, 3)], tier + 1),
  }
  if tier == 5 then
    result[3] = item("electronic-circuit", count)
    result[4] = item("advanced-circuit", count)
    result[5] = item("processing-unit", count)
  else
    result[3] = item(tier == 2 and "advanced-circuit" or "processing-unit", tier == 4 and 2 * count or count)
  end
  return result
end

local additions = {}
for _, family in ipairs(catalog.families) do
  for tier, name in ipairs(family.modules) do
    local recipe
    if family.native and tier <= 3 then
      recipe = data.raw.recipe[name]
    else
      recipe = {type = "recipe", name = name, enabled = false, results = {item(name, 1)}}
      additions[#additions + 1] = recipe
    end
    recipe.ingredients = bill(family, tier)
    recipe.energy_required = 10 * tier
  end
end
data:extend(additions)
