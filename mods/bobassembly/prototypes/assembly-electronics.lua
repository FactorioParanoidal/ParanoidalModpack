if settings.startup["bobmods-assembly-electronicmachines"].value ~= true then return end
local series = require("prototypes.assembler-series")
local item = series.item
local connector = require("prototypes.small-connector")
for _, name in ipairs({"electronics", "electronics-with-fluid"}) do
  if not data.raw["recipe-category"][name] then data:extend({{type = "recipe-category", name = name}}) end
end

series.add({
  compact = true, connector = connector, tier = 1, model = 1, sound = 2, tint = { r = 0.7, g = 0.7, b = 0.1 },
  health = 250, speed = 1, pollution = 2, power = "100kW", slots = 2,
  ingredients = { item("electronic-circuit", 5), item("steel-plate", 5), item("iron-gear-wheel", 5) },
  parents = { "automation-2" }, count = 30, packs = 2, time = 10, order = "a-c-a",
})
series.add({
  compact = true, connector = connector, tier = 2, model = 2, sound = 3, tint = { r = 0.1, g = 0.5, b = 0.7 },
  health = 350, speed = 2.25, pollution = 1, power = "213.75kW", slots = 4,
  ingredients = {
    item("bob-electronics-machine-1", 1), item("processing-unit", 5), item("steel-plate", 5), item("iron-gear-wheel", 5),
  },
  parents = { "bob-electronics-machine-1", "steel-processing", "processing-unit", "production-science-pack" },
  count = 80, packs = 4, time = 30, order = "a-c-b",
})
series.add({
  compact = true, connector = connector, tier = 3, model = 3, sound = 3, tint = { r = 0.1, g = 0.7, b = 0.1 },
  health = 450, speed = 4, pollution = 0.5, power = "360kW", slots = 6,
  ingredients = {
    item("bob-electronics-machine-2", 1), item("processing-unit", 5), item("steel-plate", 5),
    item("iron-plate", 5), item("iron-gear-wheel", 5),
  },
  parents = { "bob-electronics-machine-2", "processing-unit", "space-science-pack" },
  count = 140, packs = 6, time = 60, order = "a-c-c",
})

local freeze = require("prototypes.assembler-freezing")
for tier = 1, 3 do
  freeze(data.raw["assembling-machine"]["bob-electronics-machine-" .. tier], "50kW", tier, 1 / 3)
end

if mods["space-age"] then
  -- Prevent non electronics recipes from being craftable in an electronics assembly machine
  for _, recipe_name in pairs({
    "accumulator", "beacon", "big-electric-pole", "discharge-defense-equipment", "lightning-rod",
    "medium-electric-pole", "small-electric-pole", "solar-panel", "substation",
  }) do
    bobmods.lib.recipe.set_category(recipe_name, "crafting")
    bobmods.lib.recipe.add_additional_category(recipe_name, "electromagnetics")
  end
end
