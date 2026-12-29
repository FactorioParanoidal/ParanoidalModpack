-- Approved crafting-menu layout, after OV, Reskins and other late menu patches.
-- Recipe layout and explicit item ordering; item/entity grouping stays untouched.
local layout = require("tweaks.custom.bob-logistics-menu-beta8-data")
local pipe_graphics = require("tweaks.custom.pipe-graphics")

if not data.raw["item-group"]["bob-logistics"] then return end

local menu = require("tweaks.custom.recipe-menu-rows")
local moved, icons, missing = 0, 0, 0
for _, row in ipairs(layout.rows) do
    menu.subgroup(row.subgroup, row.group or "bob-logistics", row.order)
    for _, entry in ipairs(row.recipes) do
        if entry.item_order then
            local item = data.raw.item[entry.name]
            if item then item.order = entry.item_order end
        end
        local recipe = data.raw.recipe[entry.name]
        if recipe then
            recipe.subgroup = row.subgroup
            recipe.order = entry.order
            if entry.icon and pipe_graphics.icon_available(entry.icon) then
                menu.set_icon(recipe, entry.icon)
                icons = icons + 1
            end
            moved = moved + 1
        else
            missing = missing + 1 -- An optional owner may be absent; never recreate recipes.
            log("[bob-logistics-menu-beta8] missing approved recipe: " .. entry.name)
        end
    end
end
log(string.format("[bob-logistics-menu-beta8] approved=%d icons=%d missing=%d", moved, icons, missing))
