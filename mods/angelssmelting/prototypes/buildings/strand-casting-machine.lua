local register = require("prototypes.buildings.smelting-series")
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local stem = "__angelssmeltinggraphics__/graphics/entity/strand-casting-machine/strand-casting-machine-"

local function ports()
  return {
    series.port("input", 1000, -1, 2), series.port("input", 1000, 1, 2),
    series.port("input", 1000, -1, -2), series.port("output", 1000, 1, -2),
  }
end

local function layer(part, animated)
  local sprite = {
    filename = stem .. part .. ".png", priority = "high", width = 329, height = 392,
    shift = util.by_pixel(0, -16.5), scale = 0.5,
  }
  if animated then sprite.frame_count, sprite.line_length, sprite.animation_speed = 24, 6, 0.5 end
  return sprite
end

local function graphics()
  local light = layer("light", true)
  light.draw_as_light = true
  return {working_visualisations = {
    {always_draw = true, animation = {layers = {
      layer("idle-state"),
      {
        filename = stem .. "shadow.png", priority = "high", width = 444, height = 311,
        shift = util.by_pixel(29.5, 3.5), scale = 0.5, draw_as_shadow = true,
      },
    }}},
    {always_draw = true, apply_recipe_tint = "primary", animation = layer("recipe-mask")},
    {fadeout = true, animation = layer("working-animation", true)},
    {fadeout = true, animation = light},
  }}
end

register({
  id = "strand-casting-machine", category = "angels-strand-casting", size = 5, extension = 1,
  connector = {5, 50, 11.625}, graphics = graphics, mirror = false, ports = ports,
  sound = "__angelssmeltinggraphics__/sound/casting-machine.ogg",
})
