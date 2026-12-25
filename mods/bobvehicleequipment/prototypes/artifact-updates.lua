local p = require("prototypes.vehicle-parts")
local cost = require("__boblibrary__/equipment-cost")
local items = data.raw.item
local base = "bob-alien-artifact"
local function pair(a, b) return items[base .. "-" .. a] and items[base .. "-" .. b] end
local function artifact(name, amount, color)
  cost.once(name, color and base .. "-" .. color or base, amount)
end
local function defense(tier, color, fallback)
  artifact(p.shield[tier], fallback or 10, color)
  artifact(p.battery[tier], color and 5 or 10, color)
end
local function generators(tier, amount, color)
  artifact(p.reactor[tier], amount, color)
  artifact(p.cell[tier], amount / 2, color)
end
local function alloy(name, color, amount, fallback)
  local id = "bob-alien-" .. color .. "-alloy"
  if not cost.add(name, id, amount, "bob-alien-" .. color .. "-research") then
    cost.add(name, base .. "-" .. color, fallback)
  end
end

artifact(p.shield[3], 20)
artifact(p.turret[1], 50)
generators(3, 50)
artifact(p.laser[5], 10)
if pair("orange", "blue") then
  defense(4, "orange")
  artifact(p.turret[2], 40, "orange")
  alloy(p.laser[6], "orange", 30, 10)
  alloy(p.turret[4], "orange", 50, 80)
  defense(4, "blue")
  alloy(p.reactor[5], "blue", 80, 50)
  alloy(p.cell[5], "blue", 40, 25)
  alloy(p.laser[6], "blue", 30, 10)
else
  defense(4, nil, 30)
  artifact(p.turret[2], 80)
  generators(5, 80)
end
if pair("yellow", "purple") then
  defense(5, "yellow")
  generators(4, 50, "yellow")
  artifact(p.turret[3], 40, "yellow")
  if not cost.fluid(p.turret[4], "bob-alien-explosive", 500, "bob-alien-yellow-research") then
    artifact(p.turret[4], 120, "yellow")
  end
  defense(5, "purple")
else
  defense(5, nil, 40)
  generators(4, 60)
  artifact(p.turret[3], 120)
end
if pair("red", "green") then
  defense(6, "red")
  artifact(p.turret[3], 40, "red")
  for _, spec in ipairs({{p.reactor[5], 400}, {p.cell[5], 200}}) do
    if not cost.fluid(spec[1], "bob-alien-fire", spec[2], "bob-alien-red-research") then
      cost.add(spec[1], base .. "-red", spec[2] / 8)
    end
  end
  defense(6, "green")
  generators(4, 50, "green")
  if not cost.fluid(p.laser[6], "bob-alien-poison", 240, "bob-alien-green-research") then
    cost.add(p.laser[6], base .. "-green", 20)
  end
else
  defense(6, nil, 60)
  -- The orange/blue fallback may already have supplied this same cost.
  generators(5, 80)
  artifact(p.laser[6], 40)
  artifact(p.turret[4], 150)
end
