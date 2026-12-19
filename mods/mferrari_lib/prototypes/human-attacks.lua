-- Public MFerrari infantry weapon builders. Each call owns its nested
-- deliveries; unit-specific scaling must not change another unit's muzzle.
local sounds = require('__base__/prototypes/entity/sounds')
local category = 'humanoid_ammo_category'
local multiplier = mf_dmg_multiplier or 1

local function instant(effects)
  return {type = 'instant', target_effects = effects}
end
local function direct(delivery)
  return {type = 'direct', action_delivery = delivery}
end
local function physical(amount)
  return {type = 'damage', damage = {amount = amount, type = 'physical'}}
end
local function hit()
  return {type = 'create-entity', entity_name = 'explosion-hit'}
end
local function gunshot(volume)
  local sounds = {}
  for i = 1, 4 do
    sounds[i] = {filename = '__base__/sound/fight/gun-turret-gunshot-' .. i .. '.ogg', volume = volume}
  end
  return sounds
end

-- Optional Space Age integration. No Tesla prototype is created on import.
function mf_add_custom_tesla_prototype(name, max_jumps, jump_range)
  data:extend({{
    name = name, type = 'chain-active-trigger', max_jumps = max_jumps, max_range_per_jump = jump_range,
    jump_delay_ticks = 6, fork_chance = 0.3, fork_chance_increase_per_quality_level = 0.05,
    action = direct{
      type = 'beam', beam = 'chain-tesla-gun-beam-bounce', max_length = jump_range + 0.5,
      duration = 20, add_to_shooter = false, destroy_with_source_or_target = false, source_offset = {0, 0}
    }
  }})
end

function mfFH_make_tesla_attack(chain, damage_modifier, range, cooldown)
  return {
    type = 'beam', ammo_category = category, cooldown = cooldown or 30, range = range or 20,
    source_direction_count = 64, source_offset = {0, -3.423489 / 4}, damage_modifier = damage_modifier,
    ammo_type = {target_type = 'entity', action = direct(instant{
      -- Start the chain before damaging its target.
      {type = 'nested-result', action = direct{type = 'chain', chain = chain}},
      {type = 'nested-result', action = direct{
        type = 'beam', beam = 'chain-tesla-gun-beam-start', source_offset = {0, -1.31439},
        max_length = 30, duration = 30, add_to_shooter = false, destroy_with_source_or_target = false
      }}
    })}
  }
end

function mfFH_make_beam_attack(damage_modifier, beam, range, cooldown)
  range, cooldown = range or 15 + damage_modifier/2, cooldown or 20
  return {
    type = 'beam', ammo_category = category, cooldown = cooldown, range = range,
    source_direction_count = 64, source_offset = {0, -3.423489 / 4}, damage_modifier = damage_modifier,
    ammo_type = {action = direct{
      type = 'beam', beam = beam, max_length = range, duration = cooldown - 1, source_offset = {0, -1}
    }}
  }
end

local function rifle(damage, range, cooldown, beam)
  local shot = instant{hit(), physical(damage)}
  shot.source_effects = {type = 'create-explosion', entity_name = 'explosion-gunshot-small'}
  local deliveries = {shot}
  local attack = {
    type = 'projectile', sound = gunshot(beam and 1 or 0.4), ammo_category = category,
    cooldown = cooldown, range = range, ammo_type = {target_type = 'entity', action = direct(deliveries)}
  }
  if beam then
    attack.source_direction_count, attack.source_offset, attack.damage_modifier = 64, {0, -3.423489/4}, 1
    deliveries[2] = {
      type = 'beam', beam = beam, max_length = range, duration = 10,
      source_offset = {0, -1.31439}, target_offset = {0, -4}
    }
  else attack.warmup = 10 end
  return attack
end

function mfFH_make_sniper_attack(damage, range, cooldown, beam)
  return rifle(damage, range, cooldown, beam)
end
function mfFH_make_smg_attack(damage, range, cooldown)
  return rifle(damage, range, cooldown)
end

local function projectile_attack(projectile, damage_modifier, range, cooldown, min_range, speed, offset, warmup)
  return {
    type = 'projectile', ammo_category = category, warmup = warmup, cooldown = cooldown,
    range = range, min_range = min_range, damage_modifier = damage_modifier,
    ammo_type = {target_type = 'entity', action = direct{{
      type = 'projectile', projectile = projectile, starting_speed = speed,
      source_offset = {0, offset}, source_effects = hit()
    }}}
  }
end

function mfFH_make_rocket_attack(damage_modifier, range, cooldown, projectile, min_range)
  return projectile_attack(projectile, damage_modifier, range, cooldown, min_range, 0.005, -5, 40)
end
function mfFH_make_cannon_attack(projectile, damage_modifier, range, cooldown)
  local attack = projectile_attack(projectile, damage_modifier, range, cooldown, 10, 1, -10, 10)
  attack.sound = table.deepcopy(sounds.tank_gunshot)
  return attack
end

function mfFH_make_grenade_attack(damage_modifier, range, cooldown, projectile, min_range)
  return {
    type = 'projectile', ammo_category = category, warmup = 40, cooldown = cooldown, range = range,
    min_range = min_range, damage_modifier = damage_modifier * multiplier, projectile_creation_distance = 0.6,
    lead_target_for_projectile_speed = 0.2,
    ammo_type = {target_type = 'position', action = {
      direct{type = 'projectile', projectile = projectile, starting_speed = 0.1},
      direct(instant{{type = 'play-sound', sound = table.deepcopy(sounds.throw_projectile)}})
    }}
  }
end

function mfFH_make_melee_attack(damage)
  return {
    type = 'projectile', damage_modifier = multiplier, range = 0.5, cooldown = 40, ammo_category = 'melee',
    ammo_type = {target_type = 'entity', action = direct(instant(physical(damage)))},
    sound = {
      {filename = '__base__/sound/walking/sand-1.ogg', volume = 1},
      {filename = '__base__/sound/walking/dirt-02.ogg', volume = 1},
      {filename = '__base__/sound/walking/concrete-2.ogg', volume = 1}
    }
  }
end
