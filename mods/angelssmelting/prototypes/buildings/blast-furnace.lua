local register = require("prototypes.buildings.smelting-series")
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/blast-furnace/blast-furnace-"

local function ports()
  return {series.port("input", 1000, 0, 2), series.port("output", 1000, 0, -2)}
end

local function burner(pollution)
  return {
    type = "burner", effectivity = 1, fuel_inventory_size = 1,
    emissions_per_minute = {pollution = pollution},
    smoke = {{
      name = "smoke", deviation = {0.1, 0.1}, frequency = 10,
      north_position = {-2, -1.8}, south_position = {-2, -1.8},
      east_position = {-2, -1.8}, west_position = {-2, -1.8},
      starting_vertical_speed = 0.08, starting_frame_deviation = 60,
    }},
    light_flicker = {color = {0, 0, 0}, minimum_light_size = 0, light_intensity_to_size_coefficient = 0},
  }
end

local function glow(animation, effect)
  animation.draw_as_glow = true
  return {
    fadeout = true, effect = effect, animation = animation,
    north_position = {0, 0}, south_position = {0, 0}, east_position = {0, 0}, west_position = {0, 0},
  }
end

local function graphics()
  return {
    animation = {layers = {
      {
        filename = stem .. "base.png", priority = "high", width = 328, height = 376,
        shift = util.by_pixel(0, -13.5), scale = 0.5,
      },
      {
        filename = stem .. "shadow.png", priority = "high", width = 445, height = 245,
        shift = util.by_pixel(29, 19.5), scale = 0.5, draw_as_shadow = true,
      },
    }},
    working_visualisations = {
      glow({
        filename = stem .. "fire.png", priority = "high", width = 23, height = 50,
        shift = util.by_pixel(3, 29), scale = 0.5, frame_count = 48, line_length = 8, animation_speed = 0.5,
      }),
      glow({
        filename = stem .. "glow.png", priority = "high", width = 60, height = 43,
        shift = util.by_pixel(5, 39), scale = 0.75, blend_mode = "additive",
      }, "flicker"),
      glow({
        filename = stem .. "working-light.png", priority = "high", width = 328, height = 376,
        shift = util.by_pixel(0, -13.5), scale = 0.5, blend_mode = "additive",
      }, "flicker"),
    },
  }
end

register({
  id = "blast-furnace", category = "angels-blast-smelting", size = 5, extension = 1,
  connector = {4, 8.875, 58.625}, graphics = graphics, mirror = false,
  ports = ports, fluid_boxes_off_when_no_fluid_recipe = true,
  power = {"150kW", "200kW", "250kW", "300kW"}, burner = burner, sound = "__base__/sound/oil-refinery.ogg",
})
