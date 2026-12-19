if not mods['space-age'] then return end
local util = require('util')
local sounds = require('__space-age__.prototypes.entity.sounds')
require('__mferrari_lib__/prototypes/loot')

-- Both spawners list the same three wrigglers. Generate each pollution
-- variant exactly once; their spawn curves still belong to separate nests.
local generated = {}
local function invasion_unit(name)
  if generated[name] then return generated[name] end
  local original = data.raw.unit[name] or data.raw['spider-unit'][name]
  local unit = table.deepcopy(original)
  unit.name, unit.localised_name = 'bm-' .. name, {'entity-name.' .. name}
  unit.factoriopedia_simulation = nil
  unit.max_health = unit.max_health * (mf_hp_multiplier or 1)
  local cost = unit.absorptions_to_join_attack
  if cost and cost.spores then
    cost.pollution = cost.spores
    -- Vanilla small nests only spawn wrigglers, which normally cannot
    -- join attack groups. These invasion copies respond to pollution.
    if cost.pollution > 0 and unit.ai_settings then unit.ai_settings.join_attacks = true end
  end
  for i, building in ipairs(unit.buildable_entities or {}) do
    if building == 'gleba-spawner' or building == 'gleba-spawner-small' then
      unit.buildable_entities[i] = 'mf-' .. building
    end
  end
  data:extend({unit})
  generated[name] = unit.name
  return unit.name
end

function make_bm_gleba_spawner(name, spawns_mp)
  local nest = table.deepcopy(data.raw['unit-spawner'][name])
  nest.name, nest.localised_name = 'mf-' .. name, {'entity-name.' .. name}
  nest.absorptions_per_second = nest.absorptions_per_second or {}
  nest.absorptions_per_second.pollution = {absolute = 4, proportional = 0.002}
  nest.max_count_of_owned_units = nest.max_count_of_owned_units * spawns_mp
  nest.max_friends_around_to_spawn = nest.max_friends_around_to_spawn * spawns_mp
  nest.autoplace, nest.collision_mask, nest.factoriopedia_simulation = nil, nil, nil
  nest.loot = get_mf_loot_rpg_potion()
  for _, entry in ipairs(nest.result_units) do
    local field = entry.unit and 'unit' or 1
    entry[field] = invasion_unit(entry[field])
  end
  data:extend({nest})
end

local sprite = '__space-age__/graphics/entity/wriggler/wriggler-projectile'
function make_alienpod_projectile(name, create_entity, scale, tint)
  local function layer(suffix, shadow, color)
    return util.sprite_load(sprite .. suffix, {
      frame_count = 4, scale = 0.36 * scale, rotate_shift = true,
      tint_as_overlay = not shadow, draw_as_shadow = shadow, tint = color
    })
  end
  data:extend({{
    type = 'projectile', name = name, hidden = true, flags = {'not-on-map'},
    acceleration = 0.002, turn_speed = 0.002, max_speed = 1,
    turning_speed_increases_exponentially_with_projectile_speed = true,
    action = {type = 'direct', action_delivery = {type = 'instant', target_effects = {
      {type = 'play-sound', sound = sounds.strafer_pentapod.big.projectile_impact},
      {type = 'create-entity', entity_name = 'behemoth-spitter-die'},
      {type = 'create-entity', entity_name = create_entity, find_non_colliding_position = true}
    }}},
    animation = {layers = {layer('', false), layer('-tint', false, tint)}},
    shadow = layer('', true),
    smoke = {{name = 'smoke-fast', deviation = {0.15, 0.15}, frequency = 1,
      position = {0, 1}, starting_frame = 3, starting_frame_deviation = 5}}
  }})
end

make_bm_gleba_spawner('gleba-spawner-small', 2)
make_bm_gleba_spawner('gleba-spawner', 1)
make_alienpod_projectile('mf_alienpod_arrival_projectile_1', 'mf-gleba-spawner-small', 3)
make_alienpod_projectile('mf_alienpod_arrival_projectile_2', 'mf-gleba-spawner', 4, {r=1,g=0,b=0.2})
