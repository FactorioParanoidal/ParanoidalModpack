if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
local bills = require("prototypes.recipe.steam-bills")
local electronics = {"electronic-circuit", "advanced-circuit", "processing-unit"}
local item, recipes = bills.item, {}
for tier, name in ipairs(steam.turbines) do
  recipes[tier] = bills.recipe(name, {
    item(tier == 1 and steam.engines[3] or steam.turbines[tier - 1]), item(electronics[tier], 5),
    item(tier == 1 and "copper-plate" or "steel-plate", 25), item("iron-gear-wheel", tier == 1 and 20 or 25),
  }, 3)
end
data:extend(recipes)
