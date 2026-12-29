-- Each prototype owns its mutable sound and animation tables.
local effects = {}

function effects.sound()
  return {
    sound = {filename = "__base__/sound/steam-engine-90bpm.ogg", volume = 0.5},
    match_speed_to_activity = true,
  }
end

function effects.performance()
  return {minimum = 0.25, performance_to_activity_rate = 0.5}
end

function effects.smoke(name, variant)
  return {
    type = "trivial-smoke",
    name = name,
    flags = {"not-on-map"},
    duration = variant.duration,
    fade_in_duration = variant.fade_in,
    fade_away_duration = variant.fade_away,
    spread_duration = 200,
    slow_down_factor = 0.5,
    start_scale = 1,
    end_scale = 0,
    color = {r = 1, g = variant.tint, b = variant.tint, a = 0.1},
    cyclic = false,
    affected_by_wind = false,
    animation = {
      filename = "__base__/graphics/entity/flamethrower-fire-stream/flamethrower-explosion.png",
      priority = "extra-high",
      line_length = 6,
      width = 124,
      height = 108,
      frame_count = 36,
      scale = variant.scale,
      animation_speed = variant.speed,
      blend_mode = "additive",
      draw_as_glow = true,
    },
  }
end

return effects
