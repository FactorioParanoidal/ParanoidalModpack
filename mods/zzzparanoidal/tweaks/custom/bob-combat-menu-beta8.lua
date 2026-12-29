-- Approved Bob split and combat/defense/equipment layout, after prior menu patches.
-- Earlier Components assignments remain historical; this is the final owner of these recipes.
local layout = require("tweaks.custom.bob-combat-menu-beta8-data")

for _, group in ipairs(layout.groups) do
    if not data.raw["item-group"][group.name] then
        data:extend({table.deepcopy(group)})
    end
end

require("tweaks.custom.recipe-menu-rows").approved("bob-combat-menu-beta8", layout.rows)
