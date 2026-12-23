local p = require("prototypes.personal-parts")
local cost = require("__boblibrary__/equipment-cost")
local base, items = "bob-alien-artifact", data.raw.item
local function pair(a, b) return items[base .. "-" .. a] and items[base .. "-" .. b] end
local function artifact(name, amount, color)
  cost.once(name, color and base .. "-" .. color or base, amount)
end
local function defense(tier, amount, color)
  artifact(p.shield[tier], amount, color)
  if p.battery[tier] then artifact(p.battery[tier], amount, color) end
end
local function alloy(name, color, amount, fallback)
  local id = "bob-alien-" .. color .. "-alloy"
  if not cost.add(name, id, amount, "bob-alien-" .. color .. "-research") then
    cost.add(name, base .. "-" .. color, fallback)
  end
end
local function fluid(name, color, id, amount, fallback)
  if not cost.fluid(name, id, amount, "bob-alien-" .. color .. "-research") then
    cost.add(name, base .. "-" .. color, fallback)
  end
end

local reactor, laser = p.reactor, p.laser
if items[base] then
  artifact(p.shield[3], 10)
  artifact(p.night[3], 10)
  cost.add(reactor[2], base, 50)
  cost.add(laser[5], base, 5)
else
  cost.once(p.night[3], "processing-unit", 10)
end
if pair("orange", "blue") then
  defense(4, 5, "orange")
  alloy(laser[6], "orange", 15, 5)
  defense(4, 5, "blue")
  alloy(reactor[4], "blue", 80, 50)
  alloy(laser[6], "blue", 15, 5)
  alloy(p.legs[3], "blue", 20, 5)
else
  defense(4, 15)
  artifact(reactor[4], 80)
end
if pair("yellow", "purple") then
  defense(5, 5, "yellow")
  artifact(reactor[3], 50, "yellow")
  defense(5, 5, "purple")
else
  defense(5, 20)
  artifact(reactor[3], 60)
end
if pair("red", "green") then
  defense(6, 5, "red")
  fluid(reactor[4], "red", "bob-alien-fire", 400, 50)
  defense(6, 5, "green")
  artifact(reactor[3], 50, "green")
  fluid(laser[6], "green", "bob-alien-poison", 120, 10)
elseif items[base] then
  defense(6, 30)
  -- The orange/blue fallback can already have supplied the same stack.
  artifact(reactor[4], 80)
  artifact(laser[6], 20)
else
  cost.add(laser[6], "processing-unit", 10)
end
