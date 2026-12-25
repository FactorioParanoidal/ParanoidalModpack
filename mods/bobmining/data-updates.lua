require("prototypes.drill-updates")
require("prototypes.areadrill-updates")
require("prototypes.pumpjack-updates")
require("prototypes.water-miner-updates")

local installed = require("prototypes.series").installed
local water = settings.startup["bobmods-mining-waterminers"].value
local first = "bob-water-miner-1"
if water and mods["aai-industry"] and installed(first, first) and data.raw.technology.electronics then
  bobmods.lib.tech.add_prerequisite(first, "electronics")
end
if not mods.recycler then return end
local recipes = {}
local function append(prefix, count, owner, offset, base)
  if base and data.raw.recipe[base] then recipes[#recipes + 1] = base end
  for tier = 1, count do
    local name = prefix .. tier
    if installed(name, owner .. (tier + offset)) then recipes[#recipes + 1] = name end
  end
end
if settings.startup["bobmods-mining-areadrills"].value then append("bob-area-mining-drill-", 4, "bob-area-drills-", 0) end
if settings.startup["bobmods-mining-miningdrills"].value then append("bob-mining-drill-", 4, "bob-drills-", 1, "electric-mining-drill") end
if settings.startup["bobmods-mining-pumpjacks"].value then append("bob-pumpjack-", 3, "bob-pumpjacks-", 1, "pumpjack") end
if water then append("bob-water-miner-", 4, "bob-water-miner-", 0) end
if recipes[1] then bobmods.lib.recipe.update_recycling_recipe(recipes) end
