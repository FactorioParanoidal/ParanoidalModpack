local series = require("__angelsrefining__/prototypes/buildings/machine-series")

series.register({
  name = "angels-air-filter", subgroup = "angels-petrochem-buildings-electrolyser",
  category = "angels-petrochem-air-filtering", size = 5, extension = 0.3,
  connectors = {{4, -4.375, 62.625}},
  icon = "__angelspetrochemgraphics__/graphics/icons/air-filter.png", icon_size = 32,
  tint = angelsmods.petrochem.number_tint, sound = "__base__/sound/idle1.ogg", volume = 1,
  graphics = function()
    return {animation = {
      filename = "__angelspetrochemgraphics__/graphics/entity/air-filter/air-filter.png",
      width = 256, height = 256, frame_count = 36, line_length = 6, shift = {0.5, -0.5}, animation_speed = 0.5,
    }}
  end,
  ports = function()
    local picture = angelsmods.petrochem.electrolyserpictures
    return {series.port("input", 1000, 0, -2, picture()), series.port("output", 100, 0, 2, picture())}
  end,
  tiers = {
    {order = "b[angels-air-filter]-a", slots = 0, speed = 1, energy = "150kW", pollution = -6},
    {order = "b[angels-air-filter]-b", slots = 1, speed = 1.5, energy = "175kW", pollution = -7.2},
    {order = "b[angels-air-filter]-c", slots = 2, speed = 2.25, energy = "225kW", pollution = -8.4},
  },
})
