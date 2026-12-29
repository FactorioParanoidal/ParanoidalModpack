local p = require("prototypes.personal-parts")
local api, recipes = bobmods.lib.recipe, data.raw.recipe
local function item(name, amount) return {type = "item", name = name, amount = amount or 1} end
local function upgrade(family, tier, time, previous, ...)
  local name = family[tier]
  return {
    type = "recipe", name = name, enabled = false, energy_required = time,
    ingredients = {item(family[tier - 1], previous), ...}, results = {item(name)},
  }
end
local circuit, advanced, cpu = "electronic-circuit", "advanced-circuit", "processing-unit"
local steel, copper, wire = "steel-plate", "copper-plate", "copper-cable"

api.replace_ingredient(p.shield[1], advanced, circuit)
recipes[p.shield[2]].ingredients = {item(p.shield[1]), item(advanced, 5), item("productivity-module")}
local shields = {}
for tier = 3, 6 do
  local module = tier == 3 and "productivity-module-2" or "productivity-module-3"
  shields[#shields + 1] = upgrade(p.shield, tier, 10, 1, item(cpu, 5), item(module))
end
data:extend(shields)

api.remove_ingredient(p.battery[1], steel)
api.add_ingredient(p.battery[1], item(circuit, 5))
recipes[p.battery[2]].ingredients = {item(p.battery[1], 2), item(advanced, 5)}
data:extend({
  upgrade(p.battery, 3, 10, 2, item("battery", 10)),
  upgrade(p.battery, 4, 10, 2, item(cpu, 5)),
  upgrade(p.battery, 5, 10, 2, item(cpu, 5), item("battery", 20)),
})

local fuel = "uranium-fuel-cell"
recipes[p.reactor[1]].ingredients = {item(advanced, 100), item(steel, 250), item(fuel, 24)}
data:extend({
  upgrade(p.reactor, 2, 10, 1, item(cpu, 100), item(fuel, 36), item("low-density-structure", 50)),
  upgrade(p.reactor, 3, 10, 1, item(cpu, 100), item(fuel, 48)),
  upgrade(p.reactor, 4, 10, 1, item(cpu, 100), item(fuel, 60)),
})

api.replace_ingredient(p.night[1], advanced, circuit)
data:extend({
  upgrade(p.night, 2, 10, 1, item(advanced, 5), item("plastic-bar", 2)),
  upgrade(p.night, 3, 10, 1, item(cpu, 5), item("plastic-bar", 2)),
})

local solar = recipes[p.solar[1]]
solar.energy_required = 5
solar.ingredients = {item(circuit, 8), item(steel, 4), item(copper, 4), item(wire, 8)}
data:extend({
  upgrade(p.solar, 2, 5, 1, item(advanced, 4), item(steel, 8), item(copper, 8), item(wire, 16)),
  upgrade(p.solar, 3, 5, 1, item(cpu, 4), item(steel, 12), item(copper, 12), item(wire, 24)),
  upgrade(p.solar, 4, 7.5, 1, item(cpu, 6), item(steel, 16), item(copper, 16)),
})
if data.raw.item["bob-alien-artifact"] then api.add_ingredient(p.solar[4], item("bob-alien-artifact", 5)) end

recipes[p.laser[1]].ingredients = {item(steel, 5), item(circuit, 5), item("battery", 3)}
data:extend({
  upgrade(p.laser, 2, 10, 1, item("plastic-bar", 5), item(advanced, 5)),
  upgrade(p.laser, 3, 10, 1, item(steel, 8), item("battery", 12)),
  upgrade(p.laser, 4, 10, 1, item(steel, 16), item(cpu, 5)),
  upgrade(p.laser, 5, 10, 1, item(steel, 24), item("battery", 18)),
  upgrade(p.laser, 6, 10, 1, item(cpu, 15), item("speed-module-3"), item("efficiency-module-3")),
})

api.replace_ingredient(p.legs[1], cpu, advanced)
local function exoskeleton(tier)
  return upgrade(p.legs, tier, 10, 1, item(cpu, 10), item("iron-gear-wheel", 30), item(steel, 20), item("speed-module-" .. tier))
end
data:extend({exoskeleton(2), exoskeleton(3)})
api.replace_ingredient("belt-immunity-equipment", advanced, circuit)
