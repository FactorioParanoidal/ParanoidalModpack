-- Approved production menu, after OV, Reskins and the other late menu patches.
-- Recipes only: items, entities, unlocks and crafting mechanics stay untouched.
local layout = require("tweaks.custom.production-menu-beta8-data")

if not data.raw["item-group"].production then return end

require("tweaks.custom.recipe-menu-rows").approved("production-menu-beta8", layout.rows, "production")
