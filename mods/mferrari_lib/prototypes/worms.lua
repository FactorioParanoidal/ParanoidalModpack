require('__mferrari_lib__/prototypes/worms_animations')

-- A kit is unregistered. Callers still decide its evolution threshold,
-- placement, name, rewards and whether to expose it to map generation.
function make_new_worm(options)
  local source = options.raw or data.raw.turret['behemoth-worm-turret']
  local worm = table.deepcopy(source)
  local name, scale, tint = options.name, options.scale or 1, table.deepcopy(options.tint)
  worm.name = name
  if options.icon then worm.icon, worm.icons = options.icon, nil end
  worm.max_health = options.max_health or worm.max_health
  if options.resistances then worm.resistances = table.deepcopy(options.resistances) end
  worm.call_for_help_radius = options.call_for_help_radius or options.call_for_help or worm.call_for_help_radius
  worm.folded_animation = worm_folded_animation(scale, tint)
  worm.preparing_animation = worm_preparing_animation(scale, tint, 'forward')
  worm.prepared_animation = worm_prepared_animation(scale, tint)
  worm.prepared_alternative_animation = worm_prepared_alternative_animation(scale, tint)
  worm.starting_attack_animation = worm_start_attack_animation(scale, tint)
  worm.ending_attack_animation = worm_end_attack_animation(scale, tint)
  worm.folding_animation = worm_preparing_animation(scale, tint, 'backward')
  worm.integration = worm_integration(scale, true)
  local attack = worm.attack_parameters
  attack.damage_modifier = options.damage or attack.damage_modifier
  attack.range = options.range or attack.range
  if options.stream then attack.ammo_type.action.action_delivery.stream = options.stream end
  attack.projectile_creation_parameters = worm_shoot_shiftings(scale, scale)
  local corpse = mf_worm_corpse(name, scale, tint, 'w')
  local burrowed = mf_worm_corpse_burrowed(name, scale, tint, 'w')
  worm.corpse, worm.folded_state_corpse = corpse.name, burrowed.name
  return {worm = worm, corpse1 = corpse, corpse2 = burrowed}
end
