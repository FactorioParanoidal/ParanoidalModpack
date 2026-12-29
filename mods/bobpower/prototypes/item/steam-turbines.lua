if settings.startup["bobmods-power-steam"].value ~= true then return end
local steam = require("prototypes.steam-series")
steam.items(steam.turbines, {
  stem = "steam-turbine", order = "b[steam-power]-c", subgroup = "bob-energy-steam-engine",
  icon = "__base__/graphics/icons/steam-turbine.png", icon_size = 64,
  stack_size = 10, weight = 100000,
})
