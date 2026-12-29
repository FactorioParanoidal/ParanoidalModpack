local p = require("prototypes.vehicle-parts")
local v = require("prototypes.vehicle-equipment")
local item = v.item

-- The two series share the unlock schedule and fuel ratios, not their steel
-- bills, power curves, sprite geometry or final prerequisite.
return function(ids, power)
  local cell = ids == p.cell
  local factor = cell and 1 or 2
  local profile = {
    ids = ids, order = cell and "b[fission-cell]-%d" or "b[fission-reactor]-%d",
    weight = 100000 * factor, sound = "reactor", move = 0.7, pick = 0.6,
    width = 2, height = 2 * factor, pixels = 64, separate_icon = true, tech_size = 128 * factor,
  }
  local function generator(tier, fuel, research)
    local ingredients = {}
    if tier > 1 then ingredients[1] = item(ids[tier - 1]) end
    if tier <= 2 then
      ingredients[#ingredients + 1] = item("advanced-circuit", 30 * factor)
      local steel = tier == 1 and (cell and 60 or 100) or (cell and 100 or 150)
      ingredients[#ingredients + 1] = item("steel-plate", steel)
    else
      ingredients[#ingredients + 1] = item("processing-unit", (tier == 6 and 75 or 50) * factor)
    end
    ingredients[#ingredients + 1] = item("uranium-fuel-cell", fuel * factor)
    if tier == 3 then ingredients[#ingredients + 1] = item("low-density-structure", 25 * factor) end
    v.register(profile, tier, v.recipe(10, ingredients), {
      type = "generator-equipment", energy_source = v.energy("primary-output"), power = power[tier] .. "kW",
    }, research)
  end

  generator(1, 6, v.research(150, 30, {p.solar[1], "nuclear-power", "military-3"}, "military", "chemical"))
  generator(2, 6, v.research(200, 30, {ids[1], "production-science-pack"}, "military", "chemical", "production"))
  generator(3, 18, v.research(250, 45,
    {ids[2], "low-density-structure", "processing-unit"}, "military", "chemical", "production"))
  generator(4, 24, v.research(300, 45, {ids[3], "utility-science-pack"}, "military", "chemical", "production", "utility"))
  generator(5, 30, v.research(350, 45, {ids[4]}, "military", "chemical", "production", "utility"))
  local last = cell and {ids[5], "efficiency-module-3", "space-science-pack"} or {ids[5], "space-science-pack"}
  generator(6, 48, v.research(400, 45, last, "military", "chemical", "production", "utility", "space"))
end
