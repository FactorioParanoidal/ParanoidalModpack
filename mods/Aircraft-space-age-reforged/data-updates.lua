local aircraft = require("shared.aircraft")
local helper = require("lib.data-util")

-- Compatibility executes once, after every mod has defined its data-stage prototypes.
-- Technology updates consume the exact material choices from recipe-updates.
require("prototypes.technologies-updates")
require("compat.planet-muluna")

local car = data.raw.car.car
local vanilla_burner = car and car.energy_source
local fuels = vanilla_burner and vanilla_burner.type == "burner" and vanilla_burner.fuel_categories
local variants = {""}
if mods["AircraftRealism"] then variants[#variants + 1] = "-flying" end
if mods["space-age"] and settings.startup["carbon-fiber-aircraft"].value then
  variants[#variants + 1] = "-carbon-fiber"
  if mods["AircraftRealism"] then variants[#variants + 1] = "-carbon-fiber-flying" end
end
for _, spec in ipairs(aircraft.aircraft) do
  if spec.grid then
    local grid = data.raw["equipment-grid"][spec.grid]
    local categories = table.deepcopy(grid.equipment_categories or {})
    grid.equipment_categories = categories
    for _, category in ipairs({"vehicle", "electric-vehicles-equipment"}) do
      if data.raw["equipment-category"][category] then helper.insert_unique(categories, category) end
    end
    if spec.name ~= "jet" and data.raw["equipment-category"]["armoured-vehicle"] then
      helper.insert_unique(categories, "armoured-vehicle")
    end
  end
  -- Copy fuel categories, not the vanilla car's mutable table, including categories introduced in data.
  for _, suffix in ipairs(variants) do
    local plane = data.raw.car[spec.name .. suffix]
    if plane and fuels and plane.energy_source and plane.energy_source.type == "burner" then
      local burner = table.deepcopy(plane.energy_source)
      burner.fuel_categories = table.deepcopy(fuels)
      plane.energy_source = burner
    end
  end
end

if mods["HelicopterRevival"] then
  if settings.startup["helicopter-tech"].value and data.raw.technology["heli-technology"] then
    helper.prerequisite("heli-technology", "advanced-aerodynamics")
  end
  local grid = data.raw["equipment-grid"]["heli-equipment-grid"]
  if settings.startup["heli-equipment-grid"].value and grid then
    local categories = table.deepcopy(grid.equipment_categories or {})
    if helper.insert_unique(categories, "aircraft") then grid.equipment_categories = categories end
  end
end
