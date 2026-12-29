local ids = require("prototypes.vehicle-parts").solar
local v = require("prototypes.vehicle-equipment")
local item = v.item
local profile = {
  ids = ids, order = "a[solar-panel]-%d", weight = 200000, sound = "electric-large", move = 0.7, pick = 0.7,
  width = 2, height = 1, separate_icon = true, icon_size = 32, technology = "vehicle-solar-panel-equipment", tech_size = 128,
}
local function panel(tier, power, recipe, research)
  v.register(profile, tier, recipe, {
    type = "solar-panel-equipment", energy_source = v.energy("primary-output"), power = power,
  }, research)
end
local function standard(tier, circuit)
  local ingredients = {}
  if tier > 1 then ingredients[1] = item(ids[tier - 1]) end
  ingredients[#ingredients + 1] = item(circuit, tier == 1 and 32 or 16)
  ingredients[#ingredients + 1] = item("steel-plate", 16 * tier)
  ingredients[#ingredients + 1] = item("copper-plate", 16 * tier)
  ingredients[#ingredients + 1] = item("copper-cable", 32 * tier)
  return v.recipe(10, ingredients)
end

panel(1, "120kW", standard(1, "electronic-circuit"), v.research(100, 15, {"solar-energy", "automobilism"}))
panel(2, "180kW", standard(2, "advanced-circuit"), v.research(100, 30, {ids[1], "chemical-science-pack"}, "chemical"))
panel(3, "270kW", standard(3, "processing-unit"),
  v.research(100, 30, {ids[2], "processing-unit", "production-science-pack"}, "chemical", "production"))

if not data.raw.item["bob-alien-artifact"] then return end
panel(4, "400kW", v.recipe(15, {
  item(ids[3]), item("processing-unit", 24), item("bob-alien-artifact", 20), item("steel-plate", 64), item("copper-plate", 64),
}), v.research(100, 45, {ids[3], "utility-science-pack"}, "chemical", "production", "utility"))

if data.raw.item["bob-alien-orange-alloy"] and data.raw.fluid["bob-alien-acid"] then
  panel(5, "600kW", v.recipe(20, {
    item(ids[4]), item("processing-unit", 32), item("bob-alien-orange-alloy", 40),
    {type = "fluid", name = "bob-alien-acid", amount = 200},
  }, {"crafting-with-fluid"}), v.research(200, 45,
    {ids[4], "bob-alien-orange-research", "bob-alien-purple-research"}, "chemical", "production", "utility"))
end
