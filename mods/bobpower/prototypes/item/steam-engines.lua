if settings.startup["bobmods-power-steam"].value ~= true then return end
local steam = require("prototypes.steam-series")
steam.items(steam.engines, {
  stem = "steam-engine", order = "b[steam-power]-b", subgroup = "bob-energy-steam-engine",
  icon = "__base__/graphics/icons/steam-engine.png", icon_size = 64,
  stack_size = 10, weight = 100000,
})
