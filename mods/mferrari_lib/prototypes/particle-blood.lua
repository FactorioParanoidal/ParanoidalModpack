-- Only the red blood particle is registered here. Unlike Base particles it
-- deliberately has no water trigger, even when the spray lands in water.
local particle = 'mf-red-blood-particle'
local spray = 'maf-red-blood-fountain-hit-spray'
local function pictures(tint, dx)
  return {sheet = {
    filename = '__base__/graphics/particle/blood-particle/blood-particle.png', line_length = 12,
    width = 32, height = 24, frame_count = 12, variation_count = 7,
    tint = tint, scale = 0.5 * 0.75, shift = util.by_pixel(dx, 0.5)
  }}
end

local function burst(count, deviation, height, speed, spread, length, length_deviation, offsets, frame_deviation)
  return {
    type = 'create-particle', particle_name = particle, repeat_count = count, repeat_count_deviation = deviation,
    probability = 1, affects_target = false, show_in_tooltip = false,
    offsets = offsets or {{0, 0}}, offset_deviation = {{-0.8, -0.8}, {0.8, 0.8}},
    initial_height = height, initial_height_deviation = height,
    initial_vertical_speed = speed, initial_vertical_speed_deviation = speed,
    speed_from_center = spread, speed_from_center_deviation = spread,
    frame_speed = 1, frame_speed_deviation = frame_deviation or 0,
    tail_length = length, tail_length_deviation = length_deviation, tail_width = 3
  }
end

local function direct(effects)
  return {type = 'direct', action_delivery = {type = 'instant', target_effects = effects}}
end

data:extend({
  {
    type = 'optimized-particle', name = particle, life_time = 180,
    pictures = pictures({r=200, g=15, b=15}, 0), shadows = pictures({r=0, g=0, b=0}, 1),
    draw_shadow_when_on_ground = false, movement_modifier_when_on_ground = 0,
    render_layer = 'higher-object-under', render_layer_when_on_ground = 'corpse', regular_trigger_effect_frequency = 2
  },
  {
    type = 'explosion', name = 'maf-blood-damaged-explosion-hit', icon = '__base__/graphics/icons/small-biter.png',
    icon_size = 64, flags = {'not-on-map'}, subgroup = 'hit-effects', height = 0.3, animations = {util.empty_sprite()},
    created_effect = direct({{type = 'create-entity', entity_name = spray, repeat_count = 1}})
  },
  {
    type = 'particle-source', name = spray, subgroup = 'particles', particle = particle, icon_size = 32,
    time_to_live = 10, time_to_live_deviation = 5, time_before_start = 0, time_before_start_deviation = 0,
    height = 0.3, height_deviation = 0.1, vertical_speed = 0.02, vertical_speed_deviation = 0.08,
    horizontal_speed = 0.07, horizontal_speed_deviation = 0.04
  },
  {
    type = 'explosion', name = 'maf-blood-explosion', flags = {'not-on-map'}, hidden = true,
    subgroup = 'explosions', animations = util.empty_sprite(),
    created_effect = direct({
      burst(3, 2, 0.9, 0.03, 0.03, 12, 25, {{0, -0.8}, {0, -0.25}}, 0.02),
      burst(9, 0, 0.1, 0.075, 0.03, 21, 3),
      burst(13, 1, 0.1, 0.01, 0.05, 11, 7)
    })
  }
})
