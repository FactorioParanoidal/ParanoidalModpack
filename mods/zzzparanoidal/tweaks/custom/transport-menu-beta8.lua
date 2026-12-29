-- Restores the Beta 8 "Transport" crafting tab; final owner of the approved recipes.
-- Recipes only: items, entities, technologies, availability and mechanics stay untouched.
local layout = require("tweaks.custom.transport-menu-beta8-data")

if not data.raw["item-group"].transport then
    data:extend({{
        type = "item-group",
        name = "transport",
        order = "ac",
        icon = "__base__/graphics/technology/railway.png",
        icon_size = 256,
    }})
end

require("tweaks.custom.recipe-menu-rows").approved("transport-menu-beta8", layout.rows, "transport")
