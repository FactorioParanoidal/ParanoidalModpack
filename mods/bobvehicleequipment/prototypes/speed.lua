local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item, motor = v.item, "bob-vehicle-motor-equipment"
local profile = {
  ids = {motor, p.engine}, order = "e[vehicle-motor-%d]", weight = 100000, sound = "vehicle", move = 0.6, pick = 0.6,
  width = 2, height = 2, icon_size = 64, tech_size = 128,
}
local function drive(tier, ingredients, research)
  v.register(profile, tier, v.recipe(10, ingredients), {
    type = "movement-bonus-equipment", movement_bonus = 0.3 * tier, energy_consumption = 200 * tier .. "kW",
    energy_source = v.energy("secondary-input", tier .. "MJ", 300 * tier .. "kW"),
    categories = {"car", "tank", "spidertron", "locomotive"},
  }, research)
end

drive(1, {item("processing-unit", 10), item("electric-engine-unit", 30), item("steel-plate", 20)},
  v.research(50, 30, {p.solar[1], "electric-engine", "processing-unit"}, "chemical"))
drive(2, {item(motor), item("processing-unit", 10), item("iron-gear-wheel", 30), item("steel-plate", 20)},
  v.research(100, 30, {"production-science-pack", motor}, "chemical", "production"))
