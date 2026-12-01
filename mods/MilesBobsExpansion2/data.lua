if not bobmods then bobmods = {} end

require("prototypes.assembly")
-- Tiers 4 and 5 extend Bob's electronics family, not the general assemblers.
if settings.startup["bobmods-assembly-electronicmachines"].value then
  require("prototypes.assembly-electronics")
end
require("prototypes.electric-steel-furnace")