-- Approved thematic Components menu, after OV, Reskins and earlier menu patches.
-- Recipes only: items, entities, research and crafting mechanics stay untouched.
local layout = require("tweaks.custom.components-menu-beta8-data")

if not data.raw["item-group"]["intermediate-products"] then return end

require("tweaks.custom.recipe-menu-rows").approved("components-menu-beta8", layout.rows, "intermediate-products")
