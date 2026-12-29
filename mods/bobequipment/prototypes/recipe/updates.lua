local p = require("prototypes.personal-parts")
local cost = require("__boblibrary__/equipment-cost")
local add, fixed, replace = cost.add, cost.fixed, cost.replace
local items = data.raw.item
require("__boblibrary__/portable-roboports").update(p, {
  base_port = true, masts = 2, chargers = 2, housing = 5,
  antennas = {2, 4, 2, 2}, antenna_housing = 3, pad_housing = 2,
  bearings = {[2] = 5, [3] = 5, [4] = 5},
})

-- The panel frame, wiring and silicon substrate upgrade independently.
local solar = p.solar
if mods.bobplates then
  fixed(solar[2], "steel-plate", "bob-aluminium-plate", 4, "bob-aluminium-processing")
  fixed(solar[3], "steel-plate", "bob-titanium-plate", 4, "bob-titanium-processing")
end
fixed(solar[2], "copper-cable", "bob-tinned-copper-cable", 8)
replace(p.night[2], "plastic-bar", "bob-glass")
add(solar[1], "bob-glass", 4)
fixed(solar[2], "copper-plate", "bob-silver-plate", 4, "bob-lead-processing")
fixed(solar[3], "copper-plate", "bob-gold-plate", 4, "bob-gold-processing")
fixed(solar[3], "copper-cable", "bob-gilded-copper-cable", 8, "bob-advanced-processing-unit")
local wafer = items["bob-silicon-wafer"]
for tier, count in ipairs(wafer and {16, 12, 8} or {3, 2, 1}) do
  add(solar[tier], wafer and wafer.name or "bob-silicon-plate", count, tier == 1 and "bob-silicon-processing" or nil)
end
fixed(solar[4], "steel-plate", "bob-nitinol-alloy", 4, "bob-nitinol-processing")
replace(solar[4], "copper-plate", "bob-lead-plate")
cost.fluid(solar[4], "bob-hydrogen-chloride", 60)

local laser = p.laser
local function frame(tier, plate, gear, gate)
  local legs = p.legs[tier]
  fixed(laser[tier + 1], "steel-plate", plate, 5, gate)
  replace(legs, "steel-plate", plate, gate)
  local mechanical = tier == 2 and "bob-cobalt-processing" or gate
  if replace(legs, "iron-gear-wheel", gear .. "-gear-wheel", mechanical) then mechanical = nil end
  add(legs, gear .. "-bearing", 30, mechanical)
end
frame(2, "bob-aluminium-plate", "bob-cobalt-steel", "bob-aluminium-processing")
frame(3, "bob-titanium-plate", "bob-titanium", "bob-titanium-processing")
fixed(laser[5], "steel-plate", "bob-nitinol-alloy", 5, "bob-nitinol-processing")
for grade, tier in ipairs({3, 5}) do
  local cell = "bob-battery-" .. (grade + 1)
  local owner = tier == 5 and "bob-battery-equipment-5" or p.battery[tier]
  replace(p.battery[tier], "battery", cell, cell, owner)
  fixed(laser[tier], "battery", cell, 3, cell)
end

local cpu = "bob-advanced-processing-unit"
if items[cpu] then
  -- The first accepted replacement in each line installs its shared gate.
  -- A missing or incompatible tier must not suppress a later successful one.
  local function upgrade(family, first, last, owner)
    local gate = cpu
    for tier = first, last do
      if replace(family[tier], "processing-unit", cpu, gate, owner) then gate = nil end
    end
  end
  upgrade(p.shield, 4, 6, "bob-energy-shield-equipment-4")
  replace(p.battery[5], "processing-unit", cpu, cpu, "bob-battery-equipment-5")
  upgrade(p.reactor, 3, 4, p.reactor[3])
  for _, name in ipairs({p.night[3], solar[4], p.legs[3]}) do replace(name, "processing-unit", cpu, cpu) end
  fixed(laser[6], "processing-unit", cpu, 5, cpu)
end
require("prototypes.recipe.fission-updates")

local gems = "bob-gem-processing-3"
for index, gem in ipairs({"sapphire", "emerald", "amethyst", "topaz", "diamond"}) do
  local name = laser[index + 1]
  if add(name, "bob-" .. gem .. "-5", 1, index == 1 and gems or nil) then
    if index == 1 then bobmods.lib.recipe.remove_ingredient(name, "battery", "item") end
    if index == 2 then bobmods.lib.recipe.remove_ingredient(name, "advanced-circuit", "item") end
  end
end
replace(p.night[3], "plastic-bar", "bob-diamond-5", gems)
-- A companion may register an additional solar tier.
add("bob-solar-panel-equipment-5", "bob-diamond-5", 1, gems)
for tier = 5, 6 do replace(p.shield[tier], "productivity-module-3", "bob-productivity-module-" .. (tier - 1)) end
require("prototypes.recipe.artifact-updates")

-- The mixed cell need not exist just because thorium does. Retain the
-- uranium bill until the individual replacement has been accepted.
if items["bob-thorium-fuel-cell"] then
  fixed(p.reactor[2], "uranium-fuel-cell", "bob-plutonium-fuel-cell", 24, "bob-plutonium-fuel-cell")
  fixed(p.reactor[3], "uranium-fuel-cell", "bob-thorium-fuel-cell", 24, "bob-nuclear-power-2")
  fixed(p.reactor[4], "uranium-fuel-cell", "bob-thorium-plutonium-fuel-cell", 24, "bob-thorium-plutonium-fuel-cell")
end
