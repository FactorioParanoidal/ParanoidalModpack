-- MFerrari fire and acid streams. Base builds the sprite sheets, hit sound,
-- splash placement and water exclusions. Each call returns its own tables.
local fire_tint = {r = 1, g = 0.3, b = 0.1, a = 1}
local small_scale, big_scale, boss_scale, worm_scale = 0.6, 1.2, 2.5, 1.4

local flame = table.deepcopy(data.raw.fire['fire-flame'])
flame.name = 'mf_fire_flame'
flame.localised_name = {'entity-name.fire-flame'}
flame.initial_lifetime = 700
flame.damage_per_tick = {amount = 100 / 60, type = 'fire'}
flame.on_fuel_added_action = nil
flame.damage_multiplier_decrease_per_tick = 0.0005
flame.maximum_damage_multiplier = 1
flame.fade_out_duration = 60
flame.lifetime_increase_by = 0
data:extend({flame})

-- Keep the standalone helpers exported for other users of the library.
function get_proj_sprites(scale, tint)
  local stream = acid_stream{scale = scale, tint = table.deepcopy(tint)}
  return {particle = stream.particle, spine_animation = stream.spine_animation, shadow = stream.shadow}
end

function get_proj_sounds()
  local stream = acid_stream{scale = 1}
  return stream.initial_action[1].action_delivery.target_effects[1]
end

local function projectile(options, fire, cluster)
  local stream = acid_stream(table.deepcopy(options))
  stream.hidden, stream.working_sound, stream.target_initial_position_only = nil, nil, nil
  stream.particle_horizontal_speed = 0.2 * 0.75 * 1.5 * 1.5
  stream.particle_horizontal_speed_deviation = 0.005 * 0.70
  local impact = stream.initial_action[1].action_delivery.target_effects
  local area = stream.initial_action[2].action_delivery.target_effects
  if fire then
    local size = cluster and 4 or 6
    stream.stream_light = {intensity = 1, size = size}
    stream.ground_light = {intensity = 0.8, size = size}
    impact[#impact + 1] = {
      type = 'create-fire', entity_name = 'mf_fire_flame', initial_ground_flame_count = 30,
      tile_collision_mask = {layers = {water_tile = true}}
    }
    -- Keep the physical hit (rocks) distinct from fire damage and the sticker.
    area[2].damage = {amount = 10, type = 'physical'}
    area[#area + 1] = {type = 'damage', damage = {amount = 20, type = 'fire'}}
  else
    area[2].damage.amount = 30
  end
  if cluster then
    impact[#impact + 1] = {
      type = 'nested-result', action = {
        type = 'cluster', cluster_count = options.cluster or 5, distance = 5, distance_deviation = 20,
        action_delivery = {type = 'stream', stream = options.child_stream or 'bm-acid-stream'}
      }
    }
  end
  return stream
end

function fire_stream(options) return projectile(options, true, false) end
function fire_stream_cluster(options) return projectile(options, true, true) end
function acid_stream_cluster(options) return projectile(options, false, true) end

local function sticker(name, tint)
  return acid_sticker{
    name = name, tint = table.deepcopy(tint), slow_player_movement = 0.5,
    slow_vehicle_speed = 0.5, slow_vehicle_friction = 1.5, slow_seconds = 5
  }
end

local function splash(name, scale, tint, damage, sticker_name)
  return acid_splash_fire{
    name = name, scale = scale, tint = table.deepcopy(tint), ground_patch_scale = scale * ground_patch_scale_modifier,
    patch_tint_multiplier = patch_opacity, splash_damage_per_tick = damage, sticker_name = sticker_name
  }
end

local function acid(name, scale, builder)
  return builder{
    name = name, scale = scale, tint = table.deepcopy(stream_tint_worm_behemoth), spit_radius = stream_radius_worm_behemoth,
    particle_spawn_interval = 1, particle_spawn_timeout = 6, splash_fire_name = 'bm-acid-splash-fire', sticker_name = 'bm-acid-sticker'
  }
end

local function fire(name, scale, size, radius, count, child)
  local builder = count and fire_stream_cluster or fire_stream
  return builder{
    name = name, scale = scale, tint = fire_tint, spit_radius = radius,
    particle_spawn_interval = 1, particle_spawn_timeout = 6, splash_fire_name = 'mf-fire-splash-' .. size,
    sticker_name = 'mf-fire-sticker', cluster = count, child_stream = child
  }
end

local small, big = stream_radius_spitter_small, stream_radius_spitter_big
data:extend({
  sticker('bm-acid-sticker', sticker_tint_behemoth),
  splash('bm-acid-splash-fire', boss_scale - 1, splash_tint_worm_behemoth, 1, 'bm-acid-sticker'),
  acid('bm-acid-stream', boss_scale - 1, acid_stream),
  acid('maf-area-acid-projectile-purple', boss_scale, acid_stream_cluster),
  sticker('mf-fire-sticker', fire_tint),
  splash('mf-fire-splash-small', small_scale, fire_tint, 0.4, 'mf-fire-sticker'),
  fire('mf-fire-stream-small', small_scale, 'small', small),
  fire('mf-cluster-fire-projectile-small', small_scale, 'small', small, 2, 'mf-fire-stream-small'),
  splash('mf-fire-splash-big', big_scale, fire_tint, 0.4, 'mf-fire-sticker'),
  fire('mf-fire-stream-big', big_scale, 'big', big),
  fire('mf-cluster-fire-projectile-big', big_scale, 'big', big, 3, 'mf-fire-stream-big'),
  fire('mf-boss-fire-projectile-big', boss_scale, 'big', stream_radius_worm_behemoth, 3, 'mf-fire-stream-big'),
  fire('mf-fire-stream-small-t', worm_scale, 'small', small),
  fire('mf-cluster-fire-projectile-small-t', worm_scale + 0.5, 'small', small, 2, 'mf-fire-stream-small-t'),
  fire('mf-fire-stream-big-t', worm_scale + 1, 'big', big),
  fire('mf-cluster-fire-projectile-big-t', worm_scale + 1.1, 'big', big, 4, 'mf-fire-stream-big-t')
})
