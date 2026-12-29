--INITIALIZE
angelsmods = angelsmods or {}
angelsmods.smelting = angelsmods.smelting or {}
angelsmods.smelting.number_tint = { r = 1, g = 0.8, b = 0.0, a = 1 }

--TRIGGER CHECKS
angelsmods.trigger = angelsmods.trigger or {}

-- set refining triggers
angelsmods.trigger.ores["aluminium"] = true
angelsmods.trigger.ores["chrome"] = true
angelsmods.trigger.ores["cobalt"] = true
angelsmods.trigger.ores["manganese"] = true
angelsmods.trigger.ores["nickel"] = true
angelsmods.trigger.ores["silicon"] = true
angelsmods.trigger.ores["silver"] = true
angelsmods.trigger.ores["titanium"] = true
angelsmods.trigger.ores["tungsten"] = true
angelsmods.trigger.washing_tech = true
angelsmods.trigger.early_sintering_oven = false

--create all the tables for smelting triggers ---------------------------------
angelsmods.trigger.smelting_molds = false
angelsmods.trigger.smelting_products = angelsmods.trigger.smelting_products or {}
local products = angelsmods.trigger.smelting_products
products["enable-all"] = false -- setting to override and enable everything (debug mode)
-- Keep the product tables supplied by earlier mods. Some retain references
-- and add more products before the data-updates dependency pass.
for _, metal in ipairs({
  "brass", "bronze", "cobalt-steel", "gunmetal", "invar", "nitinol", "solder", "steel",
  "aluminium", "chrome", "cobalt", "copper", "glass", "gold", "iron", "lead", "manganese",
  "nickel", "platinum", "silicon", "silver", "stone", "tin", "titanium", "tungsten", "zinc",
}) do
  products[metal] = products[metal] or {}
end

-- Base casting products. Explicit false is distinct from an unspecified flag.
local plates = not not mods["bobplates"]
products.brass.plate = plates
products.bronze.plate = plates
products["cobalt-steel"].plate = plates
products.gunmetal.plate = plates
products.invar.plate = plates
products.nitinol.plate = plates
products.solder.wire = false
products.steel.plate = true
products.steel.rod = products.steel.rod or false
products.aluminium.plate = true
products.cobalt.plate = false
products.copper.plate = true
products.copper.wire = true
products.copper.powder = plates
products.glass.plate = plates
products.glass.fibre = false
products.glass.board = false
products.gold.plate = plates
products.gold.wire = false
products.iron.plate = true
products.lead.plate = plates
products.nickel.plate = plates
products.platinum.wire = false
products.silicon.mono = plates
products.silicon.powder = true
products.silicon.wafer = plates
products.silver.plate = plates
products.silver.wire = false
products.tin.plate = plates
products.tin.wire = false
products.titanium.plate = true
products.tungsten.plate = true
products.zinc.plate = plates

if mods["bobelectronics"] then
  local wires = {"gold", "platinum", "silver", "tin"}
  for _, metal in ipairs(wires) do angelsmods.trigger.ores[metal] = true end
  for _, metal in ipairs(wires) do products[metal].plate = true end
  for _, metal in ipairs(wires) do products[metal].wire = true end
  if plates then
    products.glass.board = true
    products.solder.wire = true
  end
end

--create building triggers -----------------------------------------------------
angelsmods.trigger.sintering_tech = true

require("prototypes.angels-smelting-category")

require("prototypes.buildings.induction-furnace")
require("prototypes.buildings.blast-furnace")
require("prototypes.buildings.chemical-furnace")
require("prototypes.buildings.casting-machine")
require("prototypes.buildings.powder-mixer")
require("prototypes.buildings.ore-processing-machine")
require("prototypes.buildings.pellet-press")
require("prototypes.buildings.sintering-oven")
require("prototypes.buildings.strand-casting-machine")
require("prototypes.buildings.cooling-tower")
require("prototypes.buildings.pipe")

require("prototypes.buildings.clay-bricks")
require("prototypes.buildings.concrete-bricks")

require("prototypes.items.angels-alloy-brass")
require("prototypes.items.angels-alloy-bronze")
require("prototypes.items.angels-alloy-cobalt-steel")
require("prototypes.items.angels-alloy-gunmetal")
require("prototypes.items.angels-alloy-invar")
require("prototypes.items.angels-alloy-nitinol")
require("prototypes.items.angels-alloy-solder")
require("prototypes.items.angels-alloy-steel")
require("prototypes.items.angels-aluminium")
require("prototypes.items.angels-chrome")
require("prototypes.items.angels-cobalt")
require("prototypes.items.angels-copper")
require("prototypes.items.angels-glass")
require("prototypes.items.angels-gold")
require("prototypes.items.angels-iron")
require("prototypes.items.angels-lead")
require("prototypes.items.angels-manganese")
require("prototypes.items.angels-nickel")
require("prototypes.items.angels-platinum")
require("prototypes.items.angels-silicon")
require("prototypes.items.angels-silver")
require("prototypes.items.angels-stone")
require("prototypes.items.angels-support")
require("prototypes.items.angels-tin")
require("prototypes.items.angels-titanium")
require("prototypes.items.angels-tungsten")
require("prototypes.items.angels-zinc")

require("prototypes.recipes.smelting-alloy-brass")
require("prototypes.recipes.smelting-alloy-bronze")
require("prototypes.recipes.smelting-alloy-cobalt-steel")
require("prototypes.recipes.smelting-alloy-gunmetal")
require("prototypes.recipes.smelting-alloy-invar")
require("prototypes.recipes.smelting-alloy-nitinol")
require("prototypes.recipes.smelting-alloy-solder")
require("prototypes.recipes.smelting-alloy-steel")
require("prototypes.recipes.smelting-aluminium")
require("prototypes.recipes.smelting-chrome")
require("prototypes.recipes.smelting-cobalt")
require("prototypes.recipes.smelting-copper")
require("prototypes.recipes.smelting-glass")
require("prototypes.recipes.smelting-gold")
require("prototypes.recipes.smelting-iron")
require("prototypes.recipes.smelting-lead")
require("prototypes.recipes.smelting-manganese")
require("prototypes.recipes.smelting-nickel")
require("prototypes.recipes.smelting-platinum")
require("prototypes.recipes.smelting-silicon")
require("prototypes.recipes.smelting-silver")
require("prototypes.recipes.smelting-stone")
require("prototypes.recipes.smelting-support")
require("prototypes.recipes.smelting-tin")
require("prototypes.recipes.smelting-titanium")
require("prototypes.recipes.smelting-tungsten")
require("prototypes.recipes.smelting-zinc")

require("prototypes.recipes.smelting-entity")

require("prototypes.technology.smelting-alloy-brass")
require("prototypes.technology.smelting-alloy-bronze")
require("prototypes.technology.smelting-alloy-cobalt-steel")
require("prototypes.technology.smelting-alloy-gunmetal")
require("prototypes.technology.smelting-alloy-invar")
require("prototypes.technology.smelting-alloy-nitinol")
require("prototypes.technology.smelting-alloy-solder")
require("prototypes.technology.smelting-alloy-steel")
require("prototypes.technology.smelting-aluminium")
require("prototypes.technology.smelting-chrome")
require("prototypes.technology.smelting-cobalt")
require("prototypes.technology.smelting-copper")
require("prototypes.technology.smelting-glass")
require("prototypes.technology.smelting-gold")
require("prototypes.technology.smelting-iron")
require("prototypes.technology.smelting-lead")
require("prototypes.technology.smelting-manganese")
require("prototypes.technology.smelting-nickel")
require("prototypes.technology.smelting-platinum")
require("prototypes.technology.smelting-silicon")
require("prototypes.technology.smelting-silver")
require("prototypes.technology.smelting-stone")
require("prototypes.technology.smelting-support")
require("prototypes.technology.smelting-tin")
require("prototypes.technology.smelting-titanium")
require("prototypes.technology.smelting-tungsten")
require("prototypes.technology.smelting-zinc")
