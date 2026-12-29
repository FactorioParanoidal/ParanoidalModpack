-- Crafting-menu layout only, after OV, Reskins and the pack's late icon overrides.
-- Explicit IDs keep subsequent category audits from sweeping recipes back here.
local layout = require("tweaks.custom.logistics-menu-beta8-data")

if not data.raw["item-group"].logistics then return end

if not data.raw["item-group"]["paranoidal-unassigned"] then
    data:extend({{
        type = "item-group",
        name = "paranoidal-unassigned",
        order = "zz[paranoidal-unassigned]",
        icon = "__base__/graphics/icons/steel-chest.png",
        icon_size = 64,
    }})
end

local menu = require("tweaks.custom.recipe-menu-rows")
local moved, icons, missing = menu.rows("logistics-menu-beta8", layout.rows, "logistics")
local parked = 0

for _, entry in ipairs(layout.unassigned) do
    local recipe = data.raw.recipe[entry.name]
    if recipe then
        local name = "paranoidal-unassigned-" .. entry.subgroup
        menu.subgroup(name, "paranoidal-unassigned", entry.subgroup_order)
        recipe.subgroup = name
        recipe.order = entry.order
        parked = parked + 1
        -- Preserve enabled/hidden, ingredients, results, unlocks and all item/entity fields.
    end
end
log(string.format("[logistics-menu-beta8] approved=%d unassigned=%d icons=%d missing=%d", moved, parked, icons, missing))
