local catalog = require("prototypes.recipe.families")
local api, item = bobmods.lib.recipe, catalog.item
local advanced = data.raw.item["bob-advanced-processing-unit"]

for _, family in ipairs(catalog.families) do
  local fourth, fifth = family.modules[4], family.modules[5]
  if advanced then
    -- Tier 4 replaces its processing units. Tier 5 still consumes all three
    -- Base circuits in addition to the advanced unit.
    if api.add_ingredient(fourth, item(advanced.name, catalog.electronics)) then
      api.remove_ingredient(fourth, "processing-unit", "item")
    end
    api.add_ingredient(fifth, item(advanced.name, catalog.electronics))
  else
    api.add_ingredient(fourth, item("advanced-circuit", catalog.electronics))
    api.add_ingredient(fifth, item("processing-unit", 4))
  end
end

if mods["aai-industry"] and not mods["bobgreenhouse"] and data.raw.item["bob-phenolic-board"] then
  api.replace_ingredient("bob-module-circuit-board", "bob-wooden-board", "bob-phenolic-board")
end

local function electronics(name)
  api.add_additional_category(name, "electronics")
end
api.add_additional_category("bob-module-circuit-board", "electronics-with-fluid")
for _, name in ipairs(catalog.boards) do api.add_additional_category(name, "electronics-with-fluid") end
electronics("bob-module-case")
electronics("bob-module-contact")
for _, family in ipairs(catalog.families) do
  for _, name in ipairs(family.processors) do electronics(name) end
  for _, name in ipairs(family.modules) do electronics(name) end
end
for _, name in ipairs(catalog.merged) do electronics(name) end
