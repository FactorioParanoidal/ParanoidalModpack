---------------------------------------------------------------------------------------------------
-- Nuclear
---------------------------------------------------------------------------------------------------
-- The merged mod always uses AngelBob's centrifuge research. Do not also
-- publish every grade on Kovarex, which that branch retires in this stage.
-- Petrochem rebuilds the entire cell bill in its update pass. Keep the
-- updated batch and U-238 quantity, replacing just the fissile component.
local grades = require("prototypes.nuclear.grades")
clowns.functions.replace_ing("uranium-fuel-cell", "uranium-235", grades[2].item, "ing")

---------------------------------------------------------------------------------------------------
-- Processing
---------------------------------------------------------------------------------------------------
local advanced = data.raw.recipe["advanced-uranium-processing"]
if advanced then
  advanced.subgroup, advanced.order = "angels-power-nuclear-processing", "a[uranium]-b[adv-processing]"
end

require("prototypes.technology-updates")

angelsmods.functions.allow_productivity("clowns-plate-osmium")
angelsmods.functions.allow_productivity("clowns-plate-depleted-uranium")

---------------------------------------------------------------------------------------------------
-- AngelBob nuclear
---------------------------------------------------------------------------------------------------
require("prototypes.angelbob.technology-overrides")
require("prototypes.angelbob.more-overrides")
