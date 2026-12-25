-- Each call builds a private action tree. The full explosion, the small
-- death effect and the saboteur rocket deliberately use different waves.
local sounds = require('__base__/prototypes/entity/sounds')
local M = {}

local function area(radius, count, delivery, hidden)
  local action = {
    type = 'area', target_entities = false, trigger_from_target = true,
    repeat_count = count, radius = radius, action_delivery = delivery
  }
  if hidden then action.show_in_tooltip = false end
  return {type = 'nested-result', action = action}
end

local function wave(name, radius, count, speed, hidden)
  return area(radius, count, {
    type = 'projectile', projectile = name, starting_speed = speed, starting_speed_deviation = 0.075
  }, hidden)
end

local function sound(effect, distance, modifier)
  effect.audible_distance_modifier = modifier
  return {type = 'play-sound', sound = effect, play_on_target_position = false, max_distance = distance}
end

local function add_waves(effects, center, range, cluster, first_count, count)
  effects[#effects+1] = wave('atomic-bomb-ground-zero-projectile', center, first_count, 0.6 * 0.8)
  effects[#effects+1] = wave('atomic-bomb-wave', range, count, 0.5 * 0.7)
  effects[#effects+1] = wave('atomic-bomb-wave-spawns-cluster-nuke-explosion', cluster, count, 0.5 * 0.7, true)
end

local function direct(effects)
  return {type = 'direct', action_delivery = {type = 'instant', target_effects = effects}}
end

function M.death(radius)
  local effects = {}
  add_waves(effects, radius, radius, radius, 1000, 500)
  return direct(effects)
end

function M.detonation(small)
  local distance = small and 400 or 1000
  local modifier = small and 2 or 3
  local effects = {{
    type = 'set-tile', tile_name = 'nuclear-ground', radius = small and 4 or 12,
    apply_projection = true, tile_collision_mask = {layers = {water_tile = true}}
  }}
  if not small then effects[#effects+1] = {type = 'destroy-cliffs', radius = 9, explosion_at_trigger = 'explosion'} end
  effects[#effects+1] = {type = 'create-entity', entity_name = 'nuke-explosion'}
  effects[#effects+1] = {
    type = 'camera-effect', duration = small and 20 or 60, ease_in_duration = 5,
    ease_out_duration = small and 20 or 60, delay = 0, strength = small and 2 or 6,
    full_strength_max_distance = small and 100 or 200, max_distance = small and 200 or 800
  }
  effects[#effects+1] = sound(sounds.nuclear_explosion(small and 0.8 or 0.9), distance, modifier)
  effects[#effects+1] = sound(sounds.nuclear_explosion_aftershock(small and 0.3 or 0.4), distance, modifier)
  effects[#effects+1] = {type = 'damage', damage = {amount = 400, type = 'explosion'}}
  effects[#effects+1] = {type = 'create-entity', entity_name = 'huge-scorchmark', offsets = {{0, -0.5}}, check_buildability = true}
  effects[#effects+1] = {type = 'invoke-tile-trigger', repeat_count = 1}
  effects[#effects+1] = {
    type = 'destroy-decoratives', include_soft_decoratives = true, include_decals = true,
    invoke_decorative_trigger = true, decoratives_with_trigger_only = false, radius = small and 4 or 14
  }
  if small then
    add_waves(effects, 7, 8, 8, 500, 500)
  else
    effects[#effects+1] = {
      type = 'create-decorative', decorative = 'nuclear-ground-patch', spawn_min_radius = 11.5,
      spawn_max_radius = 12.5, spawn_min = 30, spawn_max = 40, apply_projection = true, spread_evenly = true
    }
    add_waves(effects, 7, 35, 26, 1000, 1000)
    effects[#effects+1] = wave('atomic-bomb-wave-spawns-fire-smoke-explosion', 4, 700, 0.5 * 0.65, true)
    effects[#effects+1] = wave('atomic-bomb-wave-spawns-nuke-shockwave-explosion', 8, 1000, 0.5 * 0.65, true)
    effects[#effects+1] = wave('atomic-bomb-wave-spawns-nuclear-smoke', 26, 300, 0.5 * 0.65, true)
  end
  effects[#effects+1] = area(8, 10, {type = 'instant', target_effects = {{
    type = 'create-entity', entity_name = 'nuclear-smouldering-smoke-source',
    tile_collision_mask = {layers = {water_tile = true}}
  }}}, true)
  return direct(effects)
end

return M
