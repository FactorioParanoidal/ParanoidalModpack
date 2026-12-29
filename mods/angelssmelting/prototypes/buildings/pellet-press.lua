local register = require("prototypes.buildings.smelting-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/pellet-press/pellet-press-"

local function graphics()
  return {animation = {layers = {
    {
      filename = stem .. "base.png", priority = "high", width = 200, height = 199,
      shift = util.by_pixel(0, 0), scale = 0.5, animation_speed = 0.5, frame_count = 60, line_length = 10,
    },
    {
      filename = stem .. "shadow.png", priority = "high", width = 246, height = 132,
      shift = util.by_pixel(12, 17), scale = 0.5, animation_speed = 0.5, frame_count = 60, line_length = 6,
      draw_as_shadow = true,
    },
  }}}
end

register({
  id = "pellet-press", category = "angels-pellet-pressing", size = 3, default_mask = true,
  connector = {2, -21.25, -16.375}, graphics = graphics, mirror = false,
  power = {"200kW", "250kW", "300kW", "350kW"}, sound = "__base__/sound/idle1.ogg", volume = 0.9,
})
