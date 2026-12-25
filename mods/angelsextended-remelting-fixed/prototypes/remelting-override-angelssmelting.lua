local routes = aragasmods.functions.OV
routes.mixing("solder", { 1, 2, 3 })
routes.mixing("steel", { 1, 2, 2, 3 })

if settings.startup["remelting-smooth-integration"].value then
  for _, metal in ipairs({
    "aluminium", "chrome", "cobalt", "copper", "glass", "gold", "iron", "lead", "manganese",
    "nickel", "platinum", "silicon", "silver", "solder", "steel", "tin", "titanium", "zinc",
  }) do routes.integrated(metal, 2) end
end
