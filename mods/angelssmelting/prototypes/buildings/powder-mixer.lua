local register = require("prototypes.buildings.smelting-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/powder-mixer/powder-mixer-"

-- Keep the original publication key. Ore processing later replaces the slot,
-- not the vector already held by these four machines.
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local socket = series.connector({{32, -6.375, -39.5}})
circuit_connector_definitions["angels-ore-processing-machine"] = socket

local function graphics()
  return {animation = {layers = {
    {
      filename = stem .. "base.png", priority = "high", width = 138, height = 170,
      shift = util.by_pixel(0.5, -9.5), scale = 0.5, animation_speed = 0.5, frame_count = 4, line_length = 4,
    },
    {
      filename = stem .. "shadow.png", priority = "high", width = 183, height = 99,
      shift = util.by_pixel(13, 9), scale = 0.5, animation_speed = 0.5, repeat_count = 4, draw_as_shadow = true,
    },
  }}}
end

register({
  id = "powder-mixer", category = "angels-powder-mixing", icon = "powder-mixer-ico",
  size = 2, extension = 0.55, default_mask = true, circuit_connector = socket,
  graphics = graphics, mirror = false, power = {"100kW", "125kW", "150kW", "175kW"},
  sound = "__angelssmeltinggraphics__/sound/ore-processing-machine.ogg",
})
