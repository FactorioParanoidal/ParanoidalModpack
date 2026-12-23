require("prototypes.recipe.beacon-updates")
require("prototypes.recipe.electronics-updates")
require("prototypes.recipe.module-updates")
require("prototypes.recipe.module-merged-updates")
require("prototypes.technology.module-updates")

-- Only these recipes have changed bills since the data stage. Quality and
-- Recycler are separate providers in 2.1; absent reverse pairs stay absent.
if mods["recycler"] then
  local catalog = require("prototypes.recipe.families")
  local changed = {"beacon", "bob-beacon-2", "bob-beacon-3", "bob-module-circuit-board", "bob-module-contact"}
  for _, name in ipairs(catalog.boards) do changed[#changed + 1] = name end
  for _, family in ipairs(catalog.families) do
    for _, name in ipairs(family.processors) do changed[#changed + 1] = name end
    changed[#changed + 1] = family.modules[4]
    changed[#changed + 1] = family.modules[5]
  end
  for _, name in ipairs(catalog.merged) do changed[#changed + 1] = name end
  bobmods.lib.recipe.update_recycling_recipe(changed)
end
