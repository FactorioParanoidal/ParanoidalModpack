if not settings.startup["bobmods-power-steam"].value then return end
local boilers = require("prototypes.steam-series").boilers
local bills = require("prototypes.recipe.steam-bills")
local recipes = {}
for tier = 2, #boilers do
  recipes[#recipes + 1] = bills.recipe(boilers[tier], {bills.item(boilers[tier - 1]), bills.item("steel-plate", 5)})
end
data:extend(recipes)
