local families = require("prototypes.turret-families")
local recipes, components = {}, {}

local function item(name, amount)
  return {type = "item", name = name, amount = amount}
end

local function recipe(stem, time, ingredients, category, icon_size)
  local name = "w93-" .. stem
  local prototype = {
    type = "recipe",
    name = name,
    categories = {category or "crafting"},
    enabled = false,
    energy_required = time,
    ingredients = ingredients,
    results = {item(name, 1)},
    icon = "__scattergun_turret__/graphics/icons/" .. stem .. ".png",
    icon_size = icon_size or 64,
  }
  recipes[#recipes + 1] = prototype
  return prototype
end

recipe("scattergun-turret", 20, {
  item("stone-brick", 10), item("steel-plate", 5), item("copper-plate", 15), item("iron-gear-wheel", 10),
}, "crafting", 32)

local base, advanced = "w93-modular-turret-base", "w93-modular-turret2-base"
for _, family in ipairs(families) do
  local stem, head = family.name .. "-turret", "w93-modular-gun-" .. family.name
  local first_base = family.kind == "radar" and advanced or base
  local second_head = family.second_head_order and head .. "2" or head
  recipe(stem, 5, {item(first_base, 1), item(head, 1)})
  recipe(stem .. "2", 5, {item(advanced, 1), item(second_head, 1)})
end

-- Only bases and heads belong to the legacy productivity list, in recipe order.
local function component(stem, ingredients, category)
  local prototype = recipe("modular-" .. stem, 10, ingredients, category)
  components[#components + 1] = prototype.name
end
component("turret-base", {item("concrete", 20), item("steel-plate", 8), item("engine-unit", 1)})
component("turret2-base", {
  item("low-density-structure", 2), item("plastic-bar", 20), item("electric-engine-unit", 1), item("advanced-circuit", 4),
})
component("gun-hmg", {item("iron-plate", 6), item("electronic-circuit", 3), item("iron-gear-wheel", 3)})
component("gun-gatling", {
  item("iron-stick", 12), item("copper-plate", 8), item("advanced-circuit", 2), item("electric-engine-unit", 1),
})
component("gun-lcannon", {
  item("copper-plate", 5), item("steel-plate", 4), item("electronic-circuit", 2), item("iron-gear-wheel", 4),
})
component("gun-dcannon", {item("w93-modular-gun-lcannon", 2), item("speed-module", 1)})
component("gun-hcannon", {
  item("low-density-structure", 2), item("steel-plate", 5), item("advanced-circuit", 2),
  {type = "fluid", name = "lubricant", amount = 50},
}, "crafting-with-fluid")
component("gun-rocket", {item("steel-plate", 5), item("advanced-circuit", 2), item("rocket-launcher", 2)})
component("gun-plaser", {
  item("plastic-bar", 10), item("battery", 10), item("electronic-circuit", 5), item("speed-module", 1),
})
component("gun-tlaser", {item("plastic-bar", 10), item("battery", 10), item("efficiency-module-2", 1)})
component("gun-beam", {
  item("plastic-bar", 10), item("battery", 10), item("processing-unit", 2), item("uranium-fuel-cell", 2),
})
component("gun-radar", {item("copper-plate", 10), item("efficiency-module-2", 1), item("iron-gear-wheel", 10)})
component("gun-radar2", {
  item("copper-plate", 15), item("iron-stick", 20), item("speed-module-2", 1), item("iron-gear-wheel", 5),
})
local inserter = recipe("hardened-inserter", 0.5, {
  item("long-handed-inserter", 1), item("steel-plate", 1), item("stone-brick", 1),
})
inserter.icon_mipmaps = 4
data:extend(recipes)

for _, module in pairs(data.raw.module) do
  if module.name:find("productivity%-module") and module.limitation then
    for _, name in ipairs(components) do table.insert(module.limitation, name) end
  end
end
