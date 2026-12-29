local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item, ids = v.item, p.shield
local profile = {
  ids = ids, order = "b[shield]-%d", weight = 100000, sound = "energy-shield", move = 0.4, pick = 0.4,
  width = 2, height = 2, icon_size = 64, technology = "vehicle-shield-equipment", tech_size = 64,
}
local function shield(tier, strength, module, research)
  local ingredients
  if tier == 1 then
    ingredients = {item("electronic-circuit", 10), item("steel-plate", 20)}
  else
    ingredients = {item(ids[tier - 1]), item(tier == 2 and "advanced-circuit" or "processing-unit", 10), item(module)}
  end
  v.register(profile, tier, v.recipe(20, ingredients), {
    type = "energy-shield-equipment", max_shield_value = strength, energy_per_shield = "20kJ",
    energy_source = v.energy("primary-input", 120 * (tier + 1) .. "kJ", 150 * (tier + 1) .. "kW"),
  }, research)
end

shield(1, 90, nil, v.research(150, 15, {p.solar[1], "military-science-pack"}, "military"))
shield(2, 180, "productivity-module",
  v.research(200, 30, {ids[1], "productivity-module", "military-3"}, "military", "chemical"))
shield(3, 360, "productivity-module-2", v.research(250, 30,
  {ids[2], "productivity-module-2", "production-science-pack", "processing-unit"}, "chemical", "military", "production"))
shield(4, 600, "productivity-module-3",
  v.research(300, 45, {ids[3], "productivity-module-3"}, "chemical", "military", "production"))
-- Module upgrades for tiers 5 and 6 are optional and applied during updates.
shield(5, 960, "productivity-module-3",
  v.research(350, 45, {ids[4], "utility-science-pack"}, "chemical", "military", "production", "utility"))
shield(6, 1440, "productivity-module-3",
  v.research(400, 45, {ids[5], "space-science-pack"}, "chemical", "military", "production", "utility", "space"))
