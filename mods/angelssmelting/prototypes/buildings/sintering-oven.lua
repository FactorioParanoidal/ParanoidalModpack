local register = require("prototypes.buildings.smelting-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/sintering-oven/sintering-oven-"

-- A single socket in all directions, but a separate instance on each tier.
local function socket()
  local connector = circuit_connector_definitions.create_single(universal_connector_template,
    {variation = 18, main_offset = util.by_pixel(52, 54), shadow_offset = util.by_pixel(56, 58)})
  return {connector, connector, connector, connector}
end

local function layer(part)
  return {
    filename = stem .. part .. ".png", priority = "high", width = 326, height = 350,
    shift = util.by_pixel(-1, -6.5), scale = 0.5,
  }
end

local function graphics()
  local glow, light = layer("glow"), layer("light")
  glow.draw_as_glow, glow.blend_mode = true, "additive"
  light.draw_as_light = true
  return {
    animation = {layers = {
      layer("base"),
      {
        filename = stem .. "shadow.png", priority = "high", width = 424, height = 227,
        shift = util.by_pixel(23, 28), scale = 0.5, draw_as_shadow = true,
      },
    }},
    working_visualisations = {
      {effect = "uranium-glow", fadeout = true, animation = glow},
      {effect = "uranium-glow", fadeout = true, animation = light},
    },
  }
end

register({
  id = "sintering-oven", category = "angels-sintering", size = 5, default_mask = true,
  graphics = graphics, mirror = false, power = {"100kW", "150kW", "200kW", "250kW", "300kW"},
  levels = {
    {speed = 0.5, slots = 0, pollution = 1.2},
    {speed = 1, slots = 0, pollution = 1.8},
    {speed = 1.5, slots = 1, pollution = 2.4},
    {speed = 2, slots = 2, pollution = 3, circuit_connector = socket()},
    {speed = 3, slots = 3, pollution = 3.6, circuit_connector = socket(), letter = "d"},
  },
})
