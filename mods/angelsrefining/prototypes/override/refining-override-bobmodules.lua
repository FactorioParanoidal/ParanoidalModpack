if not mods.bobmodules then return end
local OV = angelsmods.functions.OV
if mods.angelspetrochem then OV.add_prereq("modules", "angels-chlorine-processing-1") end
local metal = mods.angelssmelting and "angels-silver-smelting-1" or mods.bobplates and "bob-lead-processing" or "plastics"
OV.add_prereq("modules", metal)
OV.remove_prereq("modules", "bob-gold-processing")
if not mods.bobplates then return end

local function item(name, amount) return {type = "item", name = name, amount = amount} end
if data.raw.item["bob-silver-plate"] then
  OV.patch_recipes({{name = "bob-module-contact", ingredients = {
    {"!!"}, item("copper-plate", 1), item("bob-silver-plate", 1),
  }}})
end
local products = mods.angelssmelting and angelsmods.trigger.smelting_products
if not (products and products.platinum and products.platinum.wire) then return end

-- Never strip the old conductors from a board when its own wire is absent.
for _, row in ipairs({
  {"bob-module-circuit-board", "tin", 2, "bob-tin-plate"},
  {"bob-module-processor-board", "silver", 4, "bob-tin-plate"},
  {"bob-module-processor-board-2", "gold", 8, "bob-silver-plate"},
  {"bob-module-processor-board-3", "platinum", 16, "bob-gold-plate"},
}) do
  local wire = "angels-wire-" .. row[2]
  if data.raw.item[wire] then
    OV.patch_recipes({{name = row[1], ingredients = {item(wire, row[3]), item(row[4], 0), item("copper-plate", 0)}}})
  end
end
