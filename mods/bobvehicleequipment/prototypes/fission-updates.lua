local p = require("prototypes.vehicle-parts")
local cost = require("__boblibrary__/equipment-cost")
local raw = data.raw
local function pair(tier, add, material, large, small, gate)
  add(p.reactor[tier], material, large, gate)
  add(p.cell[tier], material, small, gate)
end
pair(1, cost.add, "bob-lead-plate", 100, 60)
if mods.bobplates then pair(1, cost.add, "carbon", 40, 20) end
pair(2, cost.fluid, "bob-heavy-water", 50, 25, "bob-heavy-water-processing")
for _, row in ipairs({{p.reactor[3], 250}, {p.cell[3], 150}}) do
  if cost.fixed(row[1], "low-density-structure", "bob-titanium-plate", row[2], "bob-titanium-processing") then
    cost.remove_gate(row[1], "low-density-structure")
  end
end
pair(4, cost.add, "tungsten-carbide", 80, 40, "bob-tungsten-processing")
if mods["space-age"] then pair(6, cost.add, "lithium-plate", 40, 20, "cryogenic-science-pack")
else pair(4, cost.add, "lithium-plate", 40, 20, "bob-lithium-processing") end

-- Use the extended module path only when all mandatory components exist.
-- Quality is a separate, optional component in both paths.
local modules = raw.module or {}
local extended = modules["bob-speed-module-4"] and modules["bob-efficiency-module-4"]
  and modules["bob-speed-module-5"] and modules["bob-efficiency-module-5"] and modules["bob-productivity-module-5"]
local function module(name, id, count, inherited)
  if not modules[id] then return end
  if cost.once(name, id, count) and not inherited then cost.gate(name, id) end
end
for tier = 3, 4 do
  local suffix = "-module-" .. (tier - 1)
  module(p.reactor[tier], "efficiency" .. suffix, 1)
  module(p.reactor[tier], "speed" .. suffix, 1)
  module(p.cell[tier], "speed" .. suffix, 1)
end
if extended then
  module(p.reactor[5], "bob-efficiency-module-4", 1)
  module(p.reactor[5], "bob-speed-module-4", 1)
  module(p.cell[5], "bob-speed-module-4", 1)
  for _, effect in ipairs({"speed", "efficiency", "productivity"}) do
    local id = "bob-" .. effect .. "-module-5"
    module(p.reactor[6], id, 1)
    if effect ~= "efficiency" then module(p.cell[6], id, 1) end
  end
  module(p.reactor[6], "bob-quality-module-5", 1)
  module(p.turret[4], "bob-quality-module-5", 1)
  if raw.technology["bob-efficiency-module-5"] and cost.once(p.turret[4], "bob-efficiency-module-5", 1, "bob-efficiency-module-5") then
    bobmods.lib.recipe.remove_ingredient(p.turret[4], "efficiency-module-3", "item")
    cost.remove_gate(p.turret[4], "efficiency-module-3")
  end
else
  module(p.reactor[5], "productivity-module-3", 2)
  module(p.reactor[5], "quality-module-3", 2)
  module(p.reactor[6], "quality-module-3", 2, true)
  module(p.cell[5], "quality-module-3", 1)
  module(p.cell[6], "quality-module-3", 1, true)
  module(p.turret[4], "quality-module-3", 1)
  module(p.cell[5], "productivity-module-3", 1)
  for _, effect in ipairs({"efficiency", "speed", "productivity"}) do
    local id = effect .. "-module-3"
    module(p.reactor[6], id, 2, true)
    module(p.cell[6], id, 1, effect == "speed")
  end
end
pair(6, cost.add, "bob-emerald-5", 20, 10, "bob-gem-processing-3")
