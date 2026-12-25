local make = require("prototypes.machine")
local donor = "bob-electronics-machine-3"
local source = data.raw["assembling-machine"][donor]
if not (source and data.raw.item[donor] and data.raw.technology[donor]) then return end
-- The electronics setting alone does not provide either material.
if not (data.raw.item["bob-nitinol-gear-wheel"] and data.raw.item["bob-gilded-copper-cable"]) then return end

local function prerequisites(previous)
  local list = {previous}
  if data.raw.technology["bob-electronics"] then list[2] = "bob-electronics" end
  return list
end

make{
  name = "electronics-machine-4", next_upgrade = "electronics-machine-5", donor = donor, compact = true,
  health = 600, speed = 6, power = "1000kW", limit = 16, slots = 7,
  ingredients = {{donor, 4}, {"bob-nitinol-gear-wheel", 100}, {"bob-speed-module-4", 5}},
  tech = "electronics-machine-4", prerequisites = prerequisites(donor), count = 250, time = 150,
}
make{
  name = "electronics-machine-5", donor = donor, compact = true,
  health = 600, speed = 8, power = "1500kW", limit = 20, slots = 8,
  ingredients = {{"electronics-machine-4", 4}, {"bob-gilded-copper-cable", 500}, {"bob-speed-module-5", 5}},
  tech = "electronics-machine-5", prerequisites = prerequisites("electronics-machine-4"), count = 500, time = 200,
  packs = {utility = 2},
}
source.next_upgrade = "electronics-machine-4"
