require("prototypes.recipe-updates")
require("prototypes.technology-updates")
require("prototypes.aai-integration")

data.raw.item["copper-cable"].subgroup = "bob-electronic-components"
data.raw.item["copper-cable"].order = "0-a1"

if data.raw["recipe-category"]["bob-mixing-furnace"] then
  if data.raw.recipe["bob-solder-alloy"] then
    bobmods.lib.recipe.set_category("bob-solder-alloy", "bob-mixing-furnace")
  end
  if data.raw.recipe["bob-solder-alloy-lead"] then
    bobmods.lib.recipe.set_category("bob-solder-alloy-lead", "bob-mixing-furnace")
  end
end

-- Assembly does not depend on Electronics. Wait for data.lua of both mods;
-- optional wires and missing machine categories are skipped by the helper.
local function extra_category(category, names)
  if not data.raw["recipe-category"][category] then return end
  for _, name in ipairs(names) do bobmods.lib.recipe.add_additional_category(name, category) end
end
extra_category("electronics", {
  "bob-tinned-copper-cable", "bob-insulated-cable", "bob-gilded-copper-cable", "bob-solder",
  "bob-basic-electronic-components", "bob-electronic-components", "bob-wooden-board",
  "bob-phenolic-board", "bob-fibreglass-board", "bob-basic-circuit-board",
  "electronic-circuit", "advanced-circuit", "processing-unit", "bob-advanced-processing-unit",
})
-- The late Beta 8 circuit uses AAI's alternate ID. Keep the primary crafting
-- category and grant the same assembler option as the original Bob circuit.
if mods["aai-industry"] then extra_category("electronics", {"electronic-circuit-wood"}) end
extra_category("electronics-with-fluid", {
  "bob-integrated-electronics", "bob-processing-electronics", "bob-circuit-board",
  "bob-superior-circuit-board", "bob-multi-layer-circuit-board",
})

if mods["recycler"] then
  bobmods.lib.recipe.update_recycling_recipe({
    "bob-basic-electronic-components",
    "bob-electronic-components",
    "bob-integrated-electronics",
    "bob-processing-electronics",
    "electronic-circuit",
    "advanced-circuit",
    "processing-unit",
    "bob-advanced-processing-unit",
    "bob-circuit-board",
    "bob-superior-circuit-board",
    "bob-multi-layer-circuit-board",
    "arithmetic-combinator",
    "decider-combinator",
    "constant-combinator",
    "bob-insulated-cable",
    "assembling-machine-1",
    "splitter",
    "inserter",
    "lab",
    "small-lamp",
    "repair-pack",
    "electric-mining-drill",
    "radar",
    "cargo-landing-pad",
    "rocket-silo",
    "speed-module-3",
    "efficiency-module-3",
    "productivity-module-3",
    "quality-module-3",
  })
  if not mods["space-age"] then
    bobmods.lib.recipe.update_recycling_recipe({
      "satellite",
    })
  end
end
