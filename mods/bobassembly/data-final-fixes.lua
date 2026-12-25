bobmods.lib.machine.copy_categories_from("assembling-machine", "assembling-machine-3", "bob-assembling-machine-4")
bobmods.lib.machine.copy_categories_from("assembling-machine", "assembling-machine-3", "bob-assembling-machine-5")
bobmods.lib.machine.copy_categories_from("assembling-machine", "assembling-machine-3", "bob-assembling-machine-6")
bobmods.lib.machine.copy_categories_from("assembling-machine", "chemical-plant", "bob-chemical-plant-2")
bobmods.lib.machine.copy_categories_from("assembling-machine", "chemical-plant", "bob-chemical-plant-3")
bobmods.lib.machine.copy_categories_from("assembling-machine", "chemical-plant", "bob-chemical-plant-4")
bobmods.lib.machine.copy_categories_from("furnace", "steel-furnace", "bob-fluid-furnace")
bobmods.lib.machine.copy_categories_from("furnace", "electric-furnace", "bob-electric-furnace-2")
bobmods.lib.machine.copy_categories_from("furnace", "electric-furnace", "bob-electric-furnace-3")
-- The multi-purpose technology IDs are not furnace prototypes. Their
-- buildings are assemblers and keep both Bob mixing and chemistry categories.
for _, name in ipairs({"bob-electric-chemical-mixing-furnace", "bob-electric-chemical-mixing-furnace-2"}) do
  bobmods.lib.machine.copy_categories_from("furnace", "electric-furnace", name, "assembling-machine")
end

if not mods["aai-industry"] and settings.startup["bobmods-assembly-burner"].value == true then
  bobmods.lib.machine.copy_categories_from(
    "assembling-machine",
    "assembling-machine-1",
    "bob-burner-assembling-machine"
  )
  bobmods.lib.machine.copy_categories_from("assembling-machine", "assembling-machine-3", "bob-steam-assembling-machine")
end
