local register = require("prototypes.buildings.smelting-series")
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/chemical-furnace/chemical-furnace-"

local function ports()
  return {
    series.port("input", 1000, -1, 2), series.port("input", 1000, 1, 2),
    series.port("output", 1000, -1, -2), series.port("output", 1000, 1, -2),
  }
end

local function layer(part, width, height, x, y, columns, rows1, rows2)
  return {
    priority = "high", width = width, height = height, shift = util.by_pixel(x, y), scale = 0.5,
    frame_count = 36, animation_speed = 0.5,
    stripes = {
      {filename = stem .. part .. "_01.png", width_in_frames = columns, height_in_frames = rows1},
      {filename = stem .. part .. "_02.png", width_in_frames = columns, height_in_frames = rows2},
    },
  }
end

local function graphics()
  local base = layer("base", 332, 374, -1, -11.5, 6, 3, 3)
  local shadow = layer("shadow", 448, 280, 28, 12.5, 4, 7, 2)
  shadow.draw_as_shadow = true
  local light = layer("light", 332, 374, -1, -11.5, 6, 3, 3)
  light.draw_as_light = true
  return {
    animation = {layers = {base, shadow}},
    working_visualisations = {{always_draw = true, animation = light}},
  }
end

register({
  id = "chemical-furnace", order_id = "angels-chemical-furnace", category = "angels-chemical-smelting",
  size = 5, extension = 0.75, connector = {4, -4.75, 33}, graphics = graphics, mirror = false,
  ports = ports, fluid_boxes_off_when_no_fluid_recipe = true,
  power = {"150kW", "200kW", "250kW", "300kW"}, sound = "__base__/sound/oil-refinery.ogg",
})
