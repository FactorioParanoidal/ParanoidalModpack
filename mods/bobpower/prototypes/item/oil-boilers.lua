if settings.startup["bobmods-power-steam"].value ~= true then return end
local steam = require("prototypes.steam-series")
steam.items(steam.oil, {
  stem = "oil-boiler", order = "b[steam-power]-b", subgroup = "bob-energy-oil-boiler",
  icon = "__bobpower__/graphics/icons/oil-boiler.png", new_first = true,
  stack_size = 50, weight = 20000,
})
