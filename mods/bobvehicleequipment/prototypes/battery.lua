local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item, ids = v.item, p.battery
local profile = {
  ids = ids, order = "c[battery]-%d", weight = 100000, sound = "electric-small", move = 1, pick = 0.7,
  width = 1, height = 1, icon_size = 32, technology = "vehicle-battery-equipment", tech_size = 128,
}
local function battery(tier, capacity, material, research)
  local base = tier == 1 and item("battery", 5) or item(ids[tier - 1], 2)
  v.register(profile, tier, v.recipe(10, {base, material}), {
    type = "battery-equipment", energy_source = v.energy("tertiary", capacity),
  }, research)
end

battery(1, "20MJ", item("electronic-circuit", 5), v.research(50, 15, {p.solar[1], "battery"}))
battery(2, "50MJ", item("advanced-circuit", 5), v.research(100, 30, {ids[1], "chemical-science-pack"}, "chemical"))
battery(3, "120MJ", item("battery", 10), v.research(150, 30, {ids[2]}, "chemical"))
battery(4, "300MJ", item("processing-unit", 5),
  v.research(200, 45, {ids[3], "production-science-pack", "processing-unit"}, "chemical", "production"))
battery(5, "750MJ", item("battery", 20), v.research(250, 45, {ids[4]}, "chemical", "production"))
battery(6, "1800MJ", item("processing-unit", 5),
  v.research(300, 45, {ids[5], "utility-science-pack"}, "chemical", "production", "utility"))
