local series = require("__angelsrefining__/prototypes/buildings/machine-series")

local function animation(view)
  return {
    filename = "__angelspetrochemgraphics__/graphics/entity/electrolyser/electrolyser-" .. view .. ".png",
    width = 224, height = 224, frame_count = 36, line_length = 6, shift = {0, 0}, animation_speed = 0.5,
  }
end

series.register({
  name = "angels-electrolyser", subgroup = "angels-petrochem-buildings-electrolyser",
  category = "angels-petrochem-electrolyser", size = 5, extension = 0.3,
  connectors = {{4, 20.875, 62}},
  icon = "__angelspetrochemgraphics__/graphics/icons/electrolyser.png", icon_size = 32,
  tint = angelsmods.petrochem.number_tint,
  sound = "__angelspetrochemgraphics__/sound/electrolyser.ogg", volume = 0.65, audible_distance_modifier = 0.5,
  graphics = function()
    return {animation = {
      north = animation("north"), east = animation("east"), south = animation("north"), west = animation("east"),
    }}
  end,
  ports = function()
    local picture = angelsmods.petrochem.electrolyserpictures
    return {
      series.port("input", 1000, -2, -2, picture()), series.port("input", 1000, 2, -2, picture()),
      series.port("output", 100, -2, 2, picture()), series.port("output", 100, 2, 2, picture()),
    }
  end,
  tiers = {
    {order = "ab[angels-electrolyser]-a", slots = 2, speed = 1, energy = "300kW", pollution = 1.2},
    {order = "ab[angels-electrolyser]-b", slots = 2, speed = 1.5, energy = "350kW", pollution = 1.8},
    {order = "ab[angels-electrolyser]-c", slots = 2, speed = 2, energy = "400kW", pollution = 2.4},
    {order = "ab[angels-electrolyser]-d", slots = 2, speed = 2.5, energy = "450kW", pollution = 3},
  },
})
