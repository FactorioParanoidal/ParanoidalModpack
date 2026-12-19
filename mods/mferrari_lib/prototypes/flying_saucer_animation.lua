-- Half-resolution sheets. The quarter-pixel shifts compensate for the
-- transparent right/bottom padding used for odd source dimensions.
local path = '__mferrari_lib__/graphics/entity/flying_saucer/'
local function layer(name, width, height, columns, dx, dy)
  return {
    filename = path .. name .. '.png', line_length = columns, width = width, height = height,
    frame_count = 20, animation_speed = 0.12, direction_count = 1, run_mode = 'forward',
    scale = 1, shift = dx and util.by_pixel(dx, dy) or nil
  }
end

function flying_saucer_animation()
  local hull = layer('spritesheet', 346, 225, 5, 0.25, -179.75)
  local mask = layer('mask', 346, 225, 5, 0.25, -179.75)
  mask.flags, mask.apply_runtime_tint = {'mask'}, true
  mask.tint = {r=5, g=210, b=255, a=1}
  local shadow = layer('shadow', 369, 207, 4, 200.25, 0)
  shadow.draw_as_shadow = true
  return {layers = {layer('light-spritesheet', 364, 311, 5), hull, mask, shadow}}
end
