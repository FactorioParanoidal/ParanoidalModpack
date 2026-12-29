if settings.startup["bobmods-power-steam"].value ~= true then return end
local steam = require("prototypes.steam-series")
steam.items(steam.boilers, {
  stem = "boiler", order = "b[steam-power]-a", subgroup = "bob-energy-boiler",
  icon = "__base__/graphics/icons/boiler.png", icon_size = 64,
  stack_size = 50, weight = 20000,
})
