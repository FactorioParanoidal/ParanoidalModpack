-- Each attack owns its actions. The caller supplies the final damage, not
-- a level; the unit's own multiplier must not be applied a second time.
local function area(damage, radius, particles)
  return {
    type = 'area', radius = radius, force = 'enemy', ignore_collision_condition = true,
    action_delivery = {type = 'instant', target_effects = {
      {type = 'damage', damage = {amount = damage, type = 'physical'}},
      {
        type = 'create-particle', repeat_count = particles, particle_name = 'explosion-remnants-particle',
        initial_height = 0.5, speed_from_center = 0.08, speed_from_center_deviation = 0.15,
        initial_vertical_speed = 0.08, initial_vertical_speed_deviation = 0.15,
        offset_deviation = {{-0.2, -0.2}, {0.2, 0.2}}
      }
    }}
  }
end

local function melee(options)
  return {
    type = 'projectile', range = options.range, cooldown = options.cooldown,
    ammo_category = 'melee', sound = options.sound, animation = options.animation,
    ammo_type = {target_type = 'entity', action = {
      {type = 'direct', action_delivery = {type = 'instant', target_effects = {
        type = 'damage', damage = {amount = options.damage, type = 'physical'}, show_in_tooltip = true
      }}},
      area(options.splash, options.radius, options.particles)
    }}
  }
end

return {area = area, melee = melee}
