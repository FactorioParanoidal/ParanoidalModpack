local series = require("prototypes.series")
local ingredient = series.ingredient
local circuits = { "electronic-circuit", "advanced-circuit", "processing-unit", "processing-unit" }
local count = { 50, 75, 100, 150 }
local slots = { 4, 5, 6, 8 }
local colors = {
  { r = 0.7, g = 0.2, b = 0.1, a = 1 }, { r = 0.2, g = 0.35, b = 0.5, a = 1 },
  { r = 0.7, g = 0.25, b = 0.7, a = 1 }, { r = 0.25, g = 0.5, b = 0.25, a = 1 },
}
local function prerequisites(tier, previous)
  if tier == 1 then return { "steel-processing", "electric-mining-drill", "logistic-science-pack" } end
  if tier == 2 then return { previous, "chemical-science-pack" } end
  if tier == 3 then return { previous, "processing-unit", "production-science-pack" } end
  return { previous, "utility-science-pack" }
end

return function(profile)
  local items, recipes, drills, technologies = {}, {}, {}, {}
  local area = profile.area
  local prefix = area and "bob-area-mining-drill-" or "bob-mining-drill-"
  local tech = area and "bob-area-drills-" or "bob-drills-"
  local order = area and "a[items]-b-b" or "a[items]-b-a"
  for tier, values in ipairs(profile) do
    local name = prefix .. tier
    local icon = "__bobmining__/graphics/icons/electric-mining-drill-" .. (tier + 1) .. (area and "a.png" or ".png")
    items[tier] = series.item(name, icon, 64, order .. "[mining-drill-" .. tier .. "]")
    local previous = tier == 1 and "electric-mining-drill" or prefix .. (tier - 1)
    recipes[tier] = series.recipe(name, 2, {
      ingredient(previous, 1), ingredient(circuits[tier], 5), ingredient("steel-plate", 10), ingredient("iron-gear-wheel", 5),
    })
    drills[tier] = bobmods.mining.electric_mining_drill({
      name = name, icon = icon, max_health = 300 + 150 * tier, mining_speed = values.speed, animation_speed = values.speed,
      energy_usage = values.energy, resource_searching_radius = values.radius or 2.49, module_slots = slots[tier],
      tint = util.copy(colors[tier]), circuit_wire_max_distance = 7.5 + 2.5 * tier,
      emissions_per_minute = { pollution = 10 - 2 * tier }, large_area = area,
      next_upgrade = tier < #profile and prefix .. (tier + 1) or nil,
    })
    -- Regular drill technology starts at 2; area technology starts at 1.
    local level = area and tier or tier + 1
    technologies[tier] = series.technology(tech .. level, name, "__base__/graphics/technology/mining-productivity.png", 256,
      prerequisites(tier, tech .. (level - 1)), count[tier], tier + 1)
  end
  series.extend(items, recipes, drills, technologies)
end
