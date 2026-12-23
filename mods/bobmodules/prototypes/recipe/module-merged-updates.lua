local catalog = require("prototypes.recipe.families")
if not catalog.merged[1] then return end

-- Seven of each artifact only when that complete set exists. A partial set
-- follows the plain-artifact branch instead of silently requiring fewer items.
local base = "bob-alien-artifact"
if not data.raw.item[base] then return end
local inputs = {catalog.item(base, 7)}
for _, colour in ipairs({"blue", "orange", "purple", "yellow", "green", "red"}) do
  local name = base .. "-" .. colour
  if not data.raw.item[name] then
    inputs = {catalog.item(base, 50)}
    break
  end
  inputs[#inputs + 1] = catalog.item(name, 7)
end
for _, name in ipairs(catalog.merged) do
  if data.raw.recipe[name] then bobmods.lib.recipe.add_ingredients(name, inputs) end
end
