require("prototypes.drill-updates")
require("prototypes.areadrill-updates")
require("prototypes.pumpjack-updates")
require("prototypes.water-miner-updates")

local water = settings.startup["bobmods-mining-waterminers"].value and data.raw["resource-category"].water
if mods["aai-industry"] and water then bobmods.lib.tech.add_prerequisite("bob-water-miner-1", "electronics") end
if not mods["quality"] then return end

local recipes = {}
local function append(prefix, count, base)
  if base then recipes[#recipes + 1] = base end
  for tier = 1, count do recipes[#recipes + 1] = prefix .. tier end
end
if settings.startup["bobmods-mining-areadrills"].value then append("bob-area-mining-drill-", 4) end
if settings.startup["bobmods-mining-miningdrills"].value then append("bob-mining-drill-", 4, "electric-mining-drill") end
if settings.startup["bobmods-mining-pumpjacks"].value then append("bob-pumpjack-", 3, "pumpjack") end
if water then append("bob-water-miner-", 4) end
if #recipes > 0 then bobmods.lib.recipe.update_recycling_recipe(recipes) end
