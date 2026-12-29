if settings.startup["bobmods-power-steam"].value ~= true then return end
local steam = require("prototypes.steam-series")
steam.items(steam.exchangers, {
  stem = "heat-exchanger", order = "f[nuclear-energy]-b", subgroup = "bob-energy-heat-exchanger",
  icon = "__base__/graphics/icons/heat-boiler.png", icon_size = 64,
  stack_size = 50, weight = 40000,
})
