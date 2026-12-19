local atomic = require('__mferrari_lib__/prototypes/atomic-effects')
local rocket = require('__base__/prototypes/entity/rocket-projectile-pictures')

-- Pixel anchors and the deliberately rounded direction vectors, clockwise
-- from north. Do not replace these asymmetric anchors with a circle.
local anchors = {
  {0,-135,0,-1}, {24,-133,0.38,-0.92}, {48,-121,0.71,-0.71}, {76,-105,0.92,-0.38},
  {86,-73,1,0}, {74,-43,0.92,0.38}, {52,-25,0.71,0.71}, {26,-17,0.38,0.92},
  {1,-13,0,1}, {-27,-16,-0.38,0.92}, {-51,-23,-0.71,0.71}, {-71,-41,-0.92,0.38},
  {-85,-71,-1,0}, {-71,-103,-0.92,-0.38}, {-49,-119,-0.71,-0.71}, {-23,-125,-0.38,-0.92}
}
function flamethrower_shiftings(scale, offset)
  local result = {}
  for i, a in ipairs(anchors) do
    result[i] = {(i-1)/16, util.add_shift(util.mul_shift(util.by_pixel(a[1], a[2]), scale * 0.5),
      util.by_pixel(offset * a[3], offset * a[4]))}
  end
  return result
end

function flamethrower_attack_parameters(options)
  local start = {}
  for i = 1, 4 do
    start[i] = {filename = '__base__/sound/creatures/spitter-spit-start-' .. i .. '.ogg', volume = 0.27}
  end
  return {
    type = 'stream', ammo_category = 'humanoid_ammo_category',
    cooldown = options.cooldown, cooldown_deviation = options.cooldown_deviation,
    range = options.range, range_mode = options.range_mode, min_range = options.min_range,
    min_attack_distance = options.min_attack_distance, damage_modifier = options.damage_modifier, warmup = 30,
    projectile_creation_parameters = flamethrower_shiftings(options.scale, options.scale), use_shooter_direction = true,
    lead_target_for_projectile_speed = 0.2 * 0.75 * 1.5 * 1.5,
    ammo_type = {action = {type = 'direct', action_delivery = {type = 'stream', stream = 'flamethrower-fire-stream'}}},
    cyclic_sound = {
      begin_sound = start,
      middle_sound = {{filename = '__base__/sound/fight/flamethrower-mid.ogg', volume = 0}},
      end_sound = {{filename = '__base__/sound/creatures/spitter-spit-end-1.ogg', volume = 0}}
    }
  }
end

function make_flamethrower_attack(damage_modifier, range, cooldown, scale)
  return flamethrower_attack_parameters{
    range = range, min_range = 3, min_attack_distance = 18, cooldown = cooldown, cooldown_deviation = 0.15,
    damage_modifier = damage_modifier, scale = scale, range_mode = 'bounding-box-to-bounding-box'
  }
end

function add_nuker_warfare()
  -- The projectile and its magazine have distinct historical IDs.
  local projectile, ammo = 'mf-small-atomic-rocket', 'maf-small-atomic-rocket'
  if not data.raw.projectile[projectile] then
    data:extend({{
      type = 'projectile', name = projectile, flags = {'not-on-map'}, acceleration = 0.005, turn_speed = 0.003,
      turning_speed_increases_exponentially_with_projectile_speed = true, action = atomic.detonation(true),
      animation = rocket.animation({0.3, 1, 0.3}), shadow = table.deepcopy(rocket.shadow), smoke = table.deepcopy(rocket.smoke)
    }})
  end
  if data.raw.ammo[ammo] then return end
  data:extend({{
    type = 'ammo', name = ammo, icons = {{icon = '__base__/graphics/icons/atomic-bomb.png', icon_size = 64, scale = 0.6}},
    pictures = {layers = {
      {size = 64, filename = '__base__/graphics/icons/atomic-bomb.png', scale = 0.75, mipmap_count = 4},
      {size = 64, filename = '__base__/graphics/icons/atomic-bomb-light.png', draw_as_light = true,
        flags = {'light'}, scale = 0.75, mipmap_count = 4}
    }},
    ammo_category = 'humanoid_ammo_category',
    ammo_type = {
      range_modifier = 1.5, cooldown_modifier = 5, target_type = 'position',
      action = {type = 'direct', action_delivery = {
        type = 'projectile', projectile = projectile, starting_speed = 0.05,
        source_effects = {type = 'create-entity', entity_name = 'explosion-hit'}
      }}
    },
    subgroup = 'ammo', order = 'd[rocket-launcher]-c[atomic-bomb]m', stack_size = 10
  }})
end
