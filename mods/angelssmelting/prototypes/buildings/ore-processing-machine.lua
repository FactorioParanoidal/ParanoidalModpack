local register = require("prototypes.buildings.smelting-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/ore-processing-machine/ore-processing-machine-"

local function dust(tint)
  return {
    constant_speed = true, fadeout = true, apply_recipe_tint = tint,
    animation = {
      filename = stem .. "dust.png", priority = "high", width = 107, height = 170,
      shift = util.by_pixel(0, -21.5), scale = 0.5, animation_speed = 0.4, frame_count = 20, line_length = 5,
    },
  }
end

local function graphics()
  return {
    animation = {layers = {
      {
        filename = stem .. "base.png", priority = "high", width = 196, height = 206,
        shift = util.by_pixel(-0.5, -2), scale = 0.5, animation_speed = 0.5, frame_count = 25, line_length = 5,
      },
      {
        filename = stem .. "shadow.png", priority = "high", width = 243, height = 137,
        shift = util.by_pixel(12.5, 16), scale = 0.5, animation_speed = 0.5, repeat_count = 25, draw_as_shadow = true,
      },
    }},
    working_visualisations = {
      dust(), dust("primary"),
      {always_draw = true, animation = {
        filename = stem .. "top.png", priority = "high", width = 192, height = 139,
        shift = util.by_pixel(0, -22.5), scale = 0.5,
      }},
    },
  }
end

register({
  id = "ore-processing-machine", subgroup = "angels-processing-machine", category = "angels-ore-processing",
  size = 3, extension = 0.333, default_mask = true, connector = {4, -5.125, 28.125},
  graphics = graphics, mirror = false, power = {"150kW", "200kW", "250kW", "300kW"},
})
