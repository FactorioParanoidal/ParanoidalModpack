local series = require("__angelsrefining__/prototypes/buildings/machine-series")

series.register({
  name = "angels-advanced-chemical-plant", subgroup = "angels-petrochem-buildings-chemical-plant",
  category = "angels-advanced-chemistry", size = 5, extension = 0.3,
  connectors = {{4, 45.25, 65.25}},
  icon = "__angelspetrochemgraphics__/graphics/icons/advanced-chemical-plant.png", icon_size = 32,
  tint = angelsmods.petrochem.number_tint, sound = "__angelspetrochemgraphics__/sound/gas-refinery.ogg", volume = 0.45,
  graphics = function()
    return {animation = {layers = {{
      filename = "__angelspetrochemgraphics__/graphics/entity/advanced-chemical-plant/advanced-chemical-plant.png",
      width = 224, height = 224, frame_count = 16, line_length = 4, animation_speed = 0.5, shift = {0, 0},
    }}}}
  end,
  ports = function()
    return {
      series.port("input", 1000, 2, 2), series.port("input", 1000, 0, 2), series.port("input", 1000, -2, 2),
      series.port("output", 100, -2, -2), series.port("output", 100, 0, -2), series.port("output", 100, 2, -2),
    }
  end,
  tiers = {
    {order = "b[advanced]-a", slots = 2, speed = 1.5, energy = "300kW", pollution = 3.6},
    {order = "b[advanced]-b", slots = 2, speed = 2.5, energy = "400kW", pollution = 4.8},
  },
})
