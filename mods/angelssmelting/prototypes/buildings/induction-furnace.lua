local register = require("prototypes.buildings.smelting-series")
local series = require("__angelsrefining__/prototypes/buildings/machine-series")
local pipes = require("__angelssmeltinggraphics__/induction-pipes")

-- The two shadow sheets share this 36-step cycle of 15 exact cells.
local idle_shadow_frames = {
  1, 2, 3, 4, 5, 6, 7, 8, 8, 8, 8, 8, 8, 8,
  9, 10, 11, 12, 13, 14, 15,
  1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
}

local function graphics(flipped)
  local suffix = flipped and "-flipped" or ""
  local function layer(part, count, extra)
    local options = extra or {}
    options.priority, options.scale = "high", 0.5
    if count then options.frame_count, options.animation_speed = count, 0.5 end
    return util.sprite_load(pipes.stem .. part .. suffix, options)
  end

  local base = {layers = {layer("base"), layer("base-shadow", nil, {draw_as_shadow = true})}}
  local secondary, primary = pipes.views(flipped, false)
  return {
    animation = base,
    working_visualisations = {
      secondary, primary,
      {always_draw = true, render_layer = "floor", animation = layer("integration-patch")},
      {always_draw = true, animation = {layers = {
        layer("idle-animation", 36),
        layer("animation-shadow", 15, {frame_sequence = idle_shadow_frames, draw_as_shadow = true}),
      }}},
      {fadeout = true, animation = {layers = {layer("animation", 36)}}},
      {always_draw = true, apply_recipe_tint = "primary", animation = {layers = {
        layer("lower-recipe-mask", 36), layer("upper-recipe-mask", 36),
      }}},
      {always_draw = true, animation = {layers = {layer("lights", 36, {draw_as_light = true})}}},
      {fadeout = true, animation = {layers = {layer("working-lights", 36, {draw_as_light = true})}}},
    },
  }
end

register({
  id = "induction-furnace", category = "angels-induction-smelting", size = 5, extension = 0.5,
  connector = {5, -32.75, -14.5}, graphics = graphics,
  ports = function() return {series.port("output", 1000, 2, -2)} end,
})
