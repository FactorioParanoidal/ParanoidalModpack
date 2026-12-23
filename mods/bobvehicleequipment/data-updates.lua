require("prototypes.recipe-updates")
require("prototypes.technology-updates")

-- Do not infer the existence of an entire vehicle family from its last tier.
-- The setting controls Base vehicles, not the dedicated Bob and AAI grids.
local grids = data.raw["equipment-grid"]
local function equip(kind, name, grid)
  local vehicle = data.raw[kind] and data.raw[kind][name]
  if not (vehicle and grids[grid]) then return end
  vehicle.equipment_grid = grid
  if kind == "cargo-wagon" then vehicle.allow_robot_dispatch_in_automatic_mode = true end
end

if settings.startup["bobmods-vehicleequipment-enablevehiclegrids"].value then
  equip("locomotive", "locomotive", "bob-locomotive")
  equip("cargo-wagon", "cargo-wagon", "bob-cargo-wagon")
  equip("fluid-wagon", "fluid-wagon", "bob-wagon")
  equip("artillery-wagon", "artillery-wagon", "bob-armoured-wagon")
  equip("car", "car", "bob-car")
  equip("car", "tank", "bob-tank")
end

for tier = 2, 3 do
  local suffix = "-" .. tier
  for _, kind in ipairs({"locomotive", "cargo-wagon"}) do
    local name = "bob-" .. kind .. suffix
    equip(kind, name, name)
  end
  equip("fluid-wagon", "bob-fluid-wagon" .. suffix, "bob-wagon" .. suffix)
end
for tier = 1, 2 do
  local suffix = tier == 1 and "" or "-2"
  for _, kind in ipairs({"locomotive", "cargo-wagon"}) do
    local name = "bob-armoured-" .. kind .. suffix
    equip(kind, name, name)
  end
  local grid = "bob-armoured-wagon-" .. (tier + 1)
  equip("fluid-wagon", "bob-armoured-fluid-wagon" .. suffix, grid)
  equip("artillery-wagon", "bob-artillery-wagon-" .. (tier + 1), grid)
end

for _, row in ipairs({
  {"bob-tank-2", "bob-tank-2"}, {"bob-tank-3", "bob-tank-3"},
  {"vehicle-hauler", "bob-car"}, {"vehicle-chaingunner", "bob-car"}, {"vehicle-warden", "unarmed-grid"},
  {"vehicle-laser-tank", "bob-tank-2"}, {"vehicle-flame-tank", "bob-tank"},
  {"vehicle-flame-tumbler", "bob-car"}, {"ironclad", "boat-grid"},
}) do equip("car", row[1], row[2]) end
for tier, grid in ipairs({"bob-tank", "bob-tank", "bob-tank-2", "bob-tank-2", "bob-tank-3"}) do
  equip("car", tier == 1 and "vehicle-miner" or "vehicle-miner-mk" .. tier, grid)
end
local spider = grids["spidertron-equipment-grid"]
if spider then spider.equipment_categories = {"spidertron", "vehicle", "armoured-vehicle"} end

if not mods["recycler"] then return end
local p, recipes = require("prototypes.vehicle-parts"), {}
local function series(family, first, last)
  for tier = first or 1, last or #family do
    if data.raw.recipe[family[tier]] then recipes[#recipes + 1] = family[tier] end
  end
end
series(p.antenna); series(p.chargepad); series(p.robot)
series(p.solar, 1, 3); series(p.cell); series(p.reactor)
series(p.shield, 3); series(p.battery, 3); series(p.laser); series(p.turret)
recipes[#recipes + 1] = p.engine
series(p.port)
bobmods.lib.recipe.update_recycling_recipe(recipes)
-- Keep the custom reverse icons for the two upper solar panels.
for tier = 4, 5 do
  if data.raw.recipe[p.solar[tier]] then bobmods.lib.recipe.update_recycling_recipe_single(p.solar[tier], false) end
end
