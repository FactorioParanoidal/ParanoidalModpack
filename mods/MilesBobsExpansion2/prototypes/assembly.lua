local make = require("prototypes.machine")
local donor = "bob-assembling-machine-6"
local source = data.raw["assembling-machine"][donor]
if not (source and data.raw.item[donor] and data.raw.technology["automation-6"]) then return end
-- Plates is optional for Bob's Assembly. Do not leave an upgrade targeting
-- tier 7 if the gear components of this chain are not supplied.
if not (data.raw.item["bob-brass-gear-wheel"] and data.raw.item["bob-cobalt-steel-gear-wheel"]) then return end

make{
  name = "assembling-machine-7", next_upgrade = "assembling-machine-8", donor = donor,
  health = 800, speed = 4, power = "1000kW", limit = 20, slots = 7,
  ingredients = {{donor, 2}, {"bob-brass-gear-wheel", 250}, {"bob-speed-module-5", 10}},
  tech = "automation-7", prerequisites = {"automation-6"}, count = 200, time = 100,
}
make{
  name = "assembling-machine-8", next_upgrade = "assembling-machine-9", donor = donor,
  health = 900, speed = 4.5, power = "1500kW", limit = 20, slots = 8,
  ingredients = {{"assembling-machine-7", 2}, {"bob-cobalt-steel-gear-wheel", 500}, {"bob-speed-module-5", 10}},
  tech = "automation-8", prerequisites = {"automation-7"}, count = 250, time = 150,
}
make{
  name = "assembling-machine-9", donor = donor,
  health = 1000, speed = 5, power = "2000kW", limit = 20, slots = 9,
  ingredients = {{"assembling-machine-8", 2}, {"bob-speed-module-5", 5}},
  tech = "automation-9", prerequisites = {"automation-8"}, count = 500, time = 200,
  packs = {automation = 2, production = 2},
}
source.next_upgrade = "assembling-machine-7"
