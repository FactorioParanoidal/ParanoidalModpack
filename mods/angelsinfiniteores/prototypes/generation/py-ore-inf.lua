if angelsmods.refining and not angelsmods.ores.disable_ore_override then return end
local deposits = require("prototypes.generation.ore-pairs")
-- Unlike Yuoki and Tenemut, Py takes the first result (named or tuple).
deposits.external({
  "borax", "niobium", "molybdenum-ore", "ore-quartz", "raw-coal", "ore-aluminium",
  "ore-chromium", "ore-lead", "ore-nickel", "ore-tin", "ore-titanium", "ore-zinc", "oil-sand",
}, deposits.iron, true)
