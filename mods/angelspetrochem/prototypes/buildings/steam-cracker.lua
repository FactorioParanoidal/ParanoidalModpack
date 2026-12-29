local series = require("__angelsrefining__/prototypes/buildings/machine-series")

local function graphics()
  return {
    animation = {layers = {{
      filename = "__angelspetrochemgraphics__/graphics/entity/steam-cracker/steam-cracker.png",
      priority = "extra-high", width = 512, height = 512, scale = 0.5, frame_count = 1, shift = {0.5, -0.5},
    }}},
    working_visualisations = {{
      animation = {
        filename = "__angelspetrochemgraphics__/graphics/entity/oil-refinery-fire-2.0/oil-refinery-fire.png",
        line_length = 10, width = 40, height = 81, frame_count = 60, animation_speed = 0.75,
        scale = 1, shift = {-2, -3.8},
      },
      light = {intensity = 0.8, size = 6, color = {r = 1, g = 1, b = 1}},
    }},
  }
end

local function port(flow, volume, x, y, visible)
  local pipes = angelsmods.petrochem
  local mirror = visible and pipes.steamcrackerpipepictures1mirror() or pipes.steamcrackerpipepictures1()
  local box = series.port(flow, volume, x, y, visible and pipes.steamcrackerpipepictures1() or nil)
  box.mirrored_pipe_picture = mirror
  return box
end

series.register({
  name = "angels-steam-cracker", subgroup = "angels-petrochem-buildings-steam",
  category = "angels-steam-cracking", size = 5, extension = 0.6,
  connectors = {{18, -55.375, 63.375}},
  icon = "__angelspetrochemgraphics__/graphics/icons/steam-cracker.png", icon_size = 32,
  tint = angelsmods.petrochem.number_tint, sound = "__angelspetrochemgraphics__/sound/steam-cracker.ogg", volume = 0.65,
  graphics = graphics,
  ports = function()
    return {
      port("input", 1000, 1, 2, true), port("input", 1000, -1, 2, false),
      port("output", 100, 1, -2, false), port("output", 100, -1, -2, true),
    }
  end,
  tiers = {
    {order = "a[steam-cracker]-a", slots = 2, speed = 1, energy = "200kW", pollution = 1.2},
    {order = "a[steam-cracker]-b", slots = 2, speed = 1.5, energy = "225kW", pollution = 1.8},
    {order = "a[steam-cracker]-c", slots = 2, speed = 2, energy = "250kW", pollution = 2.4},
    {order = "a[steam-cracker]-d", slots = 2, speed = 2.5, energy = "275kW", pollution = 3},
  },
})
