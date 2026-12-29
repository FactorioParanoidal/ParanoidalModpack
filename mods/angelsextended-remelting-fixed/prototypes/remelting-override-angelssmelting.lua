local routes = aragasmods.functions.OV
routes.mixing("solder", { 1, 2, 3 })
routes.mixing("steel", { 1, 2, 2, 3 })

if settings.startup["remelting-smooth-integration"].value then
  for _, metal in ipairs(require("prototypes.angel-metals")) do routes.integrated(metal, 2) end
end
