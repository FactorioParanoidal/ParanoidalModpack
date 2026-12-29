-- Take the live tables here, after the other mods' data passes. This is an
-- ordered propagation, not a fixed point: e.g. tungsten enables cobalt and
-- nickel powders, and manganese can still enable iron at the end.
local products = angelsmods.trigger.smelting_products
local function ingot_for_plate_or_powder(metal)
  if metal.plate or metal.powder then metal.ingot = true end
end

-- Alloys feed both the plate and the ingot checks below.
if products.brass.plate then
  products.copper.ingot = true
  products.zinc.ingot = true
  products.tin.ingot = true
  products.lead.ingot = true
end
if products.bronze.plate then
  products.copper.ingot = true
  products.tin.ingot = true
  products.nickel.ingot = true
  products.zinc.ingot = true
end
if products["cobalt-steel"].plate then
  products.cobalt.ingot = true
  products.steel.ingot = true
end
if products.gunmetal.plate then
  products.copper.ingot = true
  products.tin.ingot = true
  products.zinc.ingot = true
end
if products.invar.plate then
  products.steel.ingot = true
  products.nickel.ingot = true
end
if products.nitinol.plate then
  products.nickel.ingot = true
  products.titanium.ingot = true
end
if products.solder.wire then
  products.tin.plate = true
  products.lead.plate = true
  products.tin.ingot = true
  products.lead.ingot = true
  products.zinc.ingot = true
  products.copper.ingot = true
  products.silver.ingot = true
end

if products.iron.rod then products.steel.rod = true end
if products.steel.rod then products.steel.plate = true end
ingot_for_plate_or_powder(products.steel)
if products.steel.ingot then products.iron.ingot = true end

ingot_for_plate_or_powder(products.aluminium)
if products.aluminium.plate then
  products.manganese.ingot = true
  products.copper.ingot = true
end
ingot_for_plate_or_powder(products.chrome)
if products.tungsten.plate then
  products.tungsten.powder = true
  products.nickel.powder = true
  products.cobalt.powder = true
end
ingot_for_plate_or_powder(products.cobalt)
if products.copper.wire then products.copper.plate = true end
ingot_for_plate_or_powder(products.copper)

if products.glass.board then products.glass.fibre = true end
if products.glass.fibre or products.glass.plate then
  products.glass.mixture = true
  products.lead.ingot = true
  products.tin.ingot = true
end

if products.gold.powder then products.gold.ingot = true end
if products.gold.wire then
  products.gold.plate = true
  products.copper.ingot = true
end
if products.gold.plate then products.gold.ingot = true end
if products.iron.powder then products.iron.ingot = true end
if products.iron.rod then products.iron.plate = true end
if products.iron.plate then products.iron.ingot = true end
ingot_for_plate_or_powder(products.lead)
ingot_for_plate_or_powder(products.nickel)
if products.platinum.wire then
  products.platinum.plate = true
  products.copper.ingot = true
end
ingot_for_plate_or_powder(products.platinum)
if products.silicon.powder then products.silicon.ingot = true end
if products.silicon.wafer then products.silicon.mono = true end
if products.silicon.mono then products.silicon.ingot = true end

-- Unlike gold, platinum and tin, silver wire needs no plate trigger.
if products.silver.wire then
  products.silver.ingot = true
  products.copper.ingot = true
end
ingot_for_plate_or_powder(products.silver)
if products.tin.wire then
  products.tin.plate = true
  products.copper.ingot = true
end
ingot_for_plate_or_powder(products.tin)
if products.titanium.plate then
  products.titanium.ingot = true
  products.manganese.ingot = true
  products.nickel.ingot = true
  products.cobalt.ingot = true
  products.chrome.ingot = true
end
if products.titanium.powder then products.titanium.ingot = true end
ingot_for_plate_or_powder(products.zinc)
ingot_for_plate_or_powder(products.manganese)
if products.manganese.ingot then products.iron.ingot = true end

--Generic recipe generation
require("prototypes.smelting-generate")
-- Overrides for refining/Angels internal; flushes OV before updating recycling.
require("prototypes.smelting-override")
