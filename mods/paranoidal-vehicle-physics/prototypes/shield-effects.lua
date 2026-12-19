-- Both sizes share the same sheets. Keep separate prototype tables because
-- other mods may adjust an individual smoke, shift or layer in later stages.
local gfx = "__paranoidal-vehicle-physics__/graphics/"
local function trail(big)
  return {
    type = "trivial-smoke", name = big and "shield-effect-big" or "shield-effect",
    duration = 45, fade_in_duration = 5, fade_away_duration = 35, spread_duration = 0,
    start_scale = 1, end_scale = 1, cyclic = true, affected_by_wind = false,
    movement_slow_down_factor = 0.5, show_when_smoke_off = true, render_layer = "wires-above",
    animation = {
      filename = gfx .. "shield-effect.png", width = 400, height = 400, frame_count = 1,
      shift = big and {0.05, 0.2} or {0, -0.03}, priority = "high", animation_speed = 0.05,
      scale = big and 0.32 or 0.26, flags = {"smoke"},
    },
  }
end

local function flash(big, variant)
  return {
    type = "smoke-with-trigger", name = "shield-effect-alternate" .. (big and "-big" or "") .. variant,
    icon = "__base__/graphics/icons/biter-spawner.png", icon_size = 64,
    flags = {"not-repairable", "not-blueprintable", "not-deconstructable", "placeable-off-grid", "not-on-map", "placeable-neutral"},
    order = "b-b-g", duration = 40, fade_in_duration = 0, fade_away_duration = 0, spread_duration = 0,
    start_scale = 1, end_scale = 1, cyclic = false, affected_by_wind = false,
    movement_slow_down_factor = 0, show_when_smoke_off = true, render_layer = "wires",
    color = {r = 1, g = 1, b = 1, a = 1},
    animation = {
      filename = gfx .. "shield-effect-alternate" .. variant .. ".png",
      line_length = 9, width = 217, height = 217, frame_count = 9, animation_speed = 0.3,
      scale = big and 0.78 or 0.62, run_mode = "forward", priority = "extra-high",
      shift = big and {0.02, 1.18} or {-0.02, 0.93},
    },
  }
end

data:extend({trail(false), trail(true), flash(false, ""), flash(false, "2"), flash(true, ""), flash(true, "2")})
