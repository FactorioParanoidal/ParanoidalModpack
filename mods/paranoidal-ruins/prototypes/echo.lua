-- One directional strip per projection: a render animation, not a second
-- character with a controller, inventory, collision mask or death events.
-- Frame sizes and shifts match base/prototypes/entity/character-animations.lua.
for row = 0, 7 do
  local function strip(file, width, height, dy)
    return {
      filename = "__base__/graphics/entity/character/level1_" .. file .. ".png",
      width = width, height = height, frame_count = 22, line_length = 22,
      y = row * height, scale = 0.5, shift = { 0, dy / 32 },
      apply_runtime_tint = true, draw_as_glow = true,
    }
  end
  data:extend({
    { type = "animation", name = "pd-legend-echo-run-" .. row,
      layers = { strip("running", 88, 132, -18), strip("running_mask", 78, 110, -22) } },
    { type = "animation", name = "pd-legend-echo-wait-" .. row,
      layers = { strip("idle", 92, 116, -21), strip("idle_mask", 56, 90, -26) } },
  })
end
