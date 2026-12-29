-- Final owner of the approved circuit recipes, after the temporary parking pass.
-- Do not change items, entities, technology, availability or crafting mechanics.
local layout = require("tweaks.custom.circuit-menu-beta8-data")

if not data.raw["item-group"].circuit then return end

require("tweaks.custom.recipe-menu-rows").approved("circuit-menu-beta8", layout.rows, "circuit")
