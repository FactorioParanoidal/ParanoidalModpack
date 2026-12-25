-- The adapters replace art but do not register connectables or alter speeds.
-- Keep the speed index local to this pass so later mods can add new variants.
local related = require("__prismatic-belts__.prototypes.connectables")
related.begin_pass()

-- Preserve priority for overlapping belt IDs, then apply optional mods in order.
require("prototypes.mods.base")
if mods["space-age"] or mods["TurboBelt"] then require("prototypes.mods.space-age") end
if mods["boblogistics"] then require("prototypes.mods.bobs") end

local function load(module, active)
	if active then require("prototypes.mods." .. module) end
end
load("5dim-transport", mods["5dim_transport"])
load("advanced-belts-sa", mods["AdvancedBeltsSA"])
load("advanced-belts", mods["AdvancedBeltsUpdated"])
load("belts-pro", mods["Belts_Pro"])
load("better-belts", mods["BetterBelts"])
load("beyond-belts", mods["beyond-belts"])
load("castra", mods["castra"])
load("ev-logistics", mods["ev-logistics"])
load("exotic-industries", mods["exotic-space-industries"] or mods["exotic-space-industries-remembrance"])
load("factorio-extended-plus", mods["FactorioExtended-Plus-Transport"] or mods["FactorioExtended-Plus-Transport2"])
load("factorioplus", mods["factorioplus"])
load("iper-belt", mods["iper-belt"])
load("krastorio", mods["Krastorio2"] or mods["Krastorio2-spaced-out"])
load("mach-speed-logistics", mods["mach-speed-logistics"])
load("matts-logistics", mods["matts-logistics"])
load("more-belts", mods["more-belts"])
load("omnimatter-energy", mods["omnimatter_energy"])
load("periodic-madness", mods["periodic-madness"])
load("promethium-belts", mods["promethium-belts"] or mods["promethium-belts-rebalance"])
load("quantum-belts", mods["quantum-belts"])
load("random-factorio-things", mods["RandomFactorioThings"])
load("rapid-belts", mods["rapid-belts-t4"])
load("slow-belts-updated", mods["slow-belts-updated"])
load("ultimate-belts", mods["UltimateBelts"] or mods["UltimateBeltsSpaceAge"] or mods["NovasUltimateBelts"] or mods["UltimateBeltsSpaceAgeFork"])
load("wood-logistics", mods["wood-logistics"])
related.end_pass()
