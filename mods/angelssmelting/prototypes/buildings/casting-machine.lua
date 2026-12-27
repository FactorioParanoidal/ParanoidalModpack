local register = require("prototypes.buildings.smelting-series")
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/casting-machine/casting-machine-"

local function ports()
  return {
    series.port("input", 1000, -1, -1),
    series.port("output", 1000, 1, -1, nil, defines.direction.east),
    series.port("input", 1000, 1, 1),
    series.port("input", 1000, -1, 1, nil, defines.direction.west),
  }
end

local function graphics(flipped)
  local suffix = flipped and "-flipped" or ""
  local function layer(part, extra)
    local options = extra or {}
    options.priority, options.scale = "high", 0.5
    options.frame_count, options.animation_speed = 49, 0.5
    return util.sprite_load(stem .. part .. suffix, options)
  end
  return {
    animation = {layers = {
      layer("animation"), layer("animation-shadow", {draw_as_shadow = true}), layer("lights", {draw_as_light = true}),
    }},
    working_visualisations = {{
      always_draw = true, render_layer = "floor",
      animation = util.sprite_load(stem .. "integration-patch" .. suffix, {priority = "high", scale = 0.5}),
    }},
  }
end

register({
  id = "casting-machine", category = "angels-casting", size = 3, extension = 0.3,
  connector = {4, -41.125, 35.125}, graphics = graphics, ports = ports,
  default_mask = true, -- Unlike the larger furnace, this machine fits under elevated rails.
})
