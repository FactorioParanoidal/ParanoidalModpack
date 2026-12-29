local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item, ids = v.item, p.laser
local profile = {
  ids = ids, order = "d[laser-defense]-%d", weight = 200000, sound = "turret", move = 0.6, pick = 0.5,
  width = 2, height = 2, icon_size = 64, technology = "vehicle-laser-defense-equipment", tech_size = 64,
}
local quality_factor = feature_flags["quality"] and 1 or 2
local function laser(tier, beam, damage, capacity, flow, ingredients, research)
  local cooldown, range = 44 - 4 * tier, 14 + tier
  local delivery = {
    type = "beam", beam = beam, max_length = range, duration = cooldown, source_offset = {0, -1.31439},
  }
  v.register(profile, tier, v.recipe(20, ingredients), {
    type = "active-defense-equipment", automatic = true, categories = {"vehicle"},
    energy_source = v.energy("secondary-input", capacity, flow),
    attack_parameters = {
      type = "beam", cooldown = cooldown, range = range, damage_modifier = 4 * damage * quality_factor,
      ammo_category = "laser", ammo_type = {
        energy_consumption = 80 + 20 * tier .. "kJ", action = {type = "direct", action_delivery = delivery},
      },
    },
  }, research)
end

laser(1, "laser-beam", 0.5, "220kJ", "1000kW",
  {item("steel-plate", 10), item("electronic-circuit", 10), item("battery", 6)},
  v.research(100, 30, {p.solar[1], "laser", "military-science-pack"}, "military"))
-- Tier 2 has a larger buffer than tier 3; it is not interpolated.
laser(2, "bob-laser-beam-sapphire", 0.8, "5200kJ", "1666kW",
  {item(ids[1]), item("plastic-bar", 10), item("advanced-circuit", 10)},
  v.research(150, 30, {ids[1], "military-3"}, "military", "chemical"))
laser(3, "bob-laser-beam-emerald", 1.1, "920kJ", "2500kW",
  {item(ids[2]), item("steel-plate", 16), item("battery", 24)},
  v.research(200, 30, {ids[2]}, "military", "chemical"))
laser(4, "bob-laser-beam-amethyst", 1.4, "1420kJ", "3500kW",
  {item(ids[3]), item("steel-plate", 24), item("processing-unit", 5)},
  v.research(250, 30, {ids[3], "processing-unit", "production-science-pack"}, "military", "chemical", "production"))
laser(5, "bob-laser-beam-topaz", 1.7, "2020kJ", "4666kW",
  {item(ids[4]), item("steel-plate", 32), item("battery", 36)},
  v.research(300, 30, {ids[4], "military-4"}, "chemical", "military", "production", "utility"))
laser(6, "bob-laser-beam-diamond", 2, "2720kJ", "6000kW",
  {item(ids[5]), item("processing-unit", 30), item("speed-module-3", 2), item("efficiency-module-3", 2)},
  v.research(350, 30, {ids[5], "speed-module-3", "efficiency-module-3"}, "chemical", "military", "production", "utility"))
