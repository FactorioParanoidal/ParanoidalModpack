require("prototypes.petrochem-global-override")

-- petrochem-global-override already flushed the OV queue before applying its recipe tints.
-- Preserve the optional developer hook: its logging callback is external to this mod.
if mods["angelsdev-unit-test"] then angelsmods.functions.OV.execute() end
require("prototypes.tips-and-tricks.tips-and-tricks")
