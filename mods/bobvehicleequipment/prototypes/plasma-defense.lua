local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item, ids = v.item, p.turret
local profile = {
  ids = ids, order = "d[big-turret]-%d", weight = 500000, sound = "turret", move = 0.6, pick = 0.5,
  width = 4, height = 4, separate_icon = true, icon_size = 64, technology = "vehicle-big-turret-equipment", tech_size = 256,
}
local function turret(tier, damage, capacity, flow, consumption, ingredients, research)
  -- The four turrets use art 3 through 6, not the equipment tier numbers.
  local picture = "vehicle-big-turret-equipment-" .. (tier + 2)
  local range = 52 + 2 * tier
  local projectile = {
    type = "projectile", projectile = "bob-plasma-projectile", starting_speed = 1,
    direction_deviation = 0, range_deviation = 0, max_range = 2 * range,
  }
  v.register(profile, tier, v.recipe(10, ingredients), {
    type = "active-defense-equipment", automatic = true, categories = {"armoured-vehicle"},
    energy_source = v.energy("secondary-input", capacity, flow),
    attack_parameters = {
      type = "projectile", cooldown = 330 - 30 * tier, damage_modifier = 6 * damage, range = range, min_range = 20,
      lead_target_for_projectile_speed = 0, projectile_center = {0, 0}, projectile_creation_distance = 0.6,
      sound = {{filename = "__base__/sound/fight/electric-beam.ogg", volume = 0.7}},
      ammo_category = "laser", ammo_type = {
        type = "projectile", target_type = "position", clamp_position = true, energy_consumption = consumption,
        action = {{type = "direct", action_delivery = {projectile}}},
      },
    },
  }, research, picture)
end

turret(1, 0.6, "24000kJ", "1500kW", "12000kJ",
  {item("steel-plate", 100), item("advanced-circuit", 25), item("battery", 40)},
  v.research(200, 30, {p.solar[1], "laser-turret", "military-3"}, "military", "chemical"))
turret(2, 0.9, "34000kJ", "2200kW", "16000kJ",
  {item(ids[1]), item("steel-plate", 200), item("processing-unit", 25), item("battery", 60)},
  v.research(250, 30, {ids[1], "processing-unit", "production-science-pack"}, "military", "chemical", "production"))
turret(3, 1.35, "45000kJ", "3500kW", "22000kJ",
  {item(ids[2]), item("steel-plate", 300), item("processing-unit", 40), item("battery", 80)},
  v.research(300, 30, {ids[2], "military-4"}, "military", "chemical", "production", "utility"))
turret(4, 1.9, "64000kJ", "5000kW", "28000kJ",
  {item(ids[3]), item("processing-unit", 50), item("low-density-structure", 10), item("efficiency-module-3")},
  v.research(350, 30, {ids[3], "space-science-pack", "efficiency-module-3"},
    "military", "chemical", "production", "utility", "space"))
