if not mods['space-age'] then return end
local util = require('util')
require('__mferrari_lib__/proto')
require('__space-age__.prototypes.entity.gleba-enemy-animations')
local level_icons = require('__mferrari_lib__/prototypes/level-icon')
local projectile = 'cyborg_strafer_projectile'
local impact = 'cyborg_electric_projectile_explosion'

data:extend({
  {
    type = 'explosion', name = impact, flags = {'not-on-map'},
    animations = {{
      filename = '__base__/graphics/entity/bigass-explosion/bigass-explosion-36f-2.png',
      priority = 'high', line_length = 6, width = 324, height = 416, frame_count = 18,
      animation_speed = 0.2, shift = util.by_pixel(0, -5), scale = 0.35,
      tint = {r=0.2, g=0.5, b=1, a=1}, draw_as_glow = true
    }},
    light = {intensity = 1, size = 20, color = {r=1, g=1, b=1}},
    sound = {filename = '__base__/sound/fight/pulse.ogg', volume = 1}
  },
  {
    type = 'projectile', name = projectile, hidden = true, flags = {'not-on-map'},
    acceleration = 0.001, turn_speed = 0.002, max_speed = 1,
    turning_speed_increases_exponentially_with_projectile_speed = true,
    hit_collision_mask = {layers = {player=true, train=true, is_object=true}, not_colliding_with_itself=true},
    force_condition = 'not-friend',
    action = {type = 'direct', action_delivery = {type = 'instant', target_effects = {
      {type = 'nested-result', action = {
        type = 'direct', action_delivery = {type = 'chain', chain = 'chain-tesla-gun-chain'}
      }},
      {type = 'nested-result', action = {
        type = 'area', radius = 1, force = 'enemy', ignore_collision_condition = true,
        action_delivery = {type = 'instant', target_effects = {
          {type = 'damage', damage = {amount = 80, type = 'electric'}},
          {type = 'create-entity', entity_name = impact}
        }}
      }}
    }}},
    animation = {filename = '__mferrari_lib__/graphics/icon/electric_ball.png', width = 256, height = 256, scale = 0.15}
  }
})

local leg_path = '__space-age__/graphics/entity/strafer/legs/'
local function leg_layer(file, tint, overlay)
  return util.sprite_load(leg_path .. file, {
    scale = 0.5, direction_count = 32, multiply_shift = 0, tint = tint,
    tint_as_overlay = overlay, surface = 'gleba', usage = 'enemy'
  })
end

local layers = {middle = {
  {key = 'middle', row = 1}, {key = 'middle_shadow', row = 1, draw_as_shadow = true},
  {key = 'middle_tint', row = 1}, {key = 'reflection_middle', row = 1, draw_as_water_reflection = true}
}}

local function leg_part(file, tint, mask, part, width, height, shift)
  return {
    layers = layers, graphics_properties = {middle_offset_from_top = 0.01, middle_offset_from_bottom = 0.01},
    middle = leg_layer(file, tint, true), middle_shadow = leg_layer(file .. '-shadow'),
    middle_tint = leg_layer(file .. '-mask', mask),
    reflection_middle = {
      filename = leg_path .. 'strafer-legs-' .. part .. '-stretchable-water-reflection.png',
      width = width, height = height, line_length = 1, direction_count = 1,
      scale = 0.25, shift = util.by_pixel(shift, 0), surface = 'gleba', usage = 'enemy'
    }
  }
end

local function leg_prototype(name, scale, speed, tints, resistances)
  -- The Space Age builder copies each input layer and derives the knee
  -- shadow from row 2. No extra copy or unused joint sheet is needed.
  local graphics = create_leg_graphics_set(scale * 0.8, {
    leg_lower_part = leg_part('leg-shin', tints.body, tints.mask, 'lower', 72, 384, 0.5),
    leg_upper_part = leg_part('leg-thigh', tints.body_thigh or tints.body, tints.mask_thigh or tints.mask, 'upper', 80, 256, -2),
    leg_joint = leg_layer('leg-knee', tints.body, true),
    leg_joint_tint = leg_layer('leg-knee-mask', tints.mask, true)
  })
  return {
    type = 'spider-leg', name = name, hidden = true, localised_name = {'entity-name.leg'},
    collision_box = {{-0.05, -0.05}, {0.05, 0.05}}, selection_box = {{-0.5, -0.5}, {0.5, 0.5}},
    collision_mask = {layers = {player=true, train=true, is_object=true}}, flags = {'not-repairable'},
    icon = '__space-age__/graphics/icons/medium-strafer.png',
    walking_sound_volume_modifier = 1.2, walking_sound_speed_modifier = 0.5,
    target_position_randomisation_distance = 0.25 * scale, minimal_step_size = scale, stretch_force_scalar = 1.5,
    initial_movement_speed = 0.06 * speed, movement_acceleration = 0.03 * speed, max_health = 100,
    base_position_selection_distance = 6 * scale, movement_based_position_selection_distance = 4 * scale,
    hip_flexibility = 1, knee_height = 1, knee_distance_factor = 0.5, ankle_height = 0,
    selectable_in_game = false, resistances = table.deepcopy(resistances), graphics_set = graphics
  }
end

local orientations = {0.85, 0.65, 0.45, 0.25, 0.05}
local gait = {1, 3, 5, 2, 4}
local function engine(leg, scale)
  local spec = {walking_group_overlap = 0.6, legs = {}}
  for i, angle in ipairs(orientations) do
    spec.legs[i] = {
      leg = leg, mount_position = util.rotate_position({0, -0.25 * scale}, angle),
      ground_position = util.rotate_position({0, -5 * scale}, angle),
      walking_group = gait[i], leg_hit_the_ground_trigger = get_leg_hit_the_ground_trigger()
    }
  end
  return spec
end

local function torso(scale, tint)
  local function layer(suffix, width, height)
    return {
      direction_count = 32, line_length = 8, width = width, height = height, scale = 0.5 * scale,
      filename = '__space-age__/graphics/entity/capture-robot-rocket/capture-robot' .. suffix .. '.png'
    }
  end
  local mask = layer('-mask', 148, 148)
  mask.tint, mask.tint_as_overlay = table.deepcopy(tint), true
  local shadow = layer('-shadow', 248, 134)
  shadow.shift, shadow.draw_as_shadow = util.by_pixel(30, 9.5), true
  return {
    animation = {layers = {layer('', 190, 184), mask}},
    base_animation = {layers = {layer('', 190, 184)}},
    base_render_layer = 'higher-object-above', render_layer = 'under-elevated',
    shadow_animation = shadow, shadow_base_animation = table.deepcopy(shadow),
    water_reflection = {pictures = {
      filename = '__space-age__/graphics/entity/strafer/torso/strafer-body-water-reflection.png',
      width = 448, height = 448, scale = 0.5 * scale, shift = {0, 0}, variation_count = 1
    }}
  }
end

local replaced = {
  graphics_set=true, spider_engine=true, ai_settings=true, resistances=true, dying_trigger_effect=true,
  factoriopedia_simulation=true, icons=true, absorptions_to_join_attack=true
}
local function new_strafer()
  local unit = {}
  for key, value in pairs(data.raw['spider-unit']['small-strafer-pentapod']) do
    if not replaced[key] then unit[key] = value end
  end
  return table.deepcopy(unit)
end

function make_cyborg_strafer(prefix, scale, health, damage, speed, tints, localised_name)
  local unit = new_strafer()
  local boss = prefix:find('boss', 1, true)
  unit.name, unit.order = 'cyborg_strafer-' .. prefix, 'mf_strafer-' .. prefix
  unit.localised_name = localised_name or {'entity-name.' .. unit.name}
  unit.icon, unit.icon_size = '__mferrari_lib__/graphics/icon/cyborg_strafer.png', 64
  if boss then level_icons(unit, tonumber(prefix:match('(%d+)$'))) end
  unit.collision_box = scale_box(unit.collision_box, scale+1)
  unit.selection_box = scale_box(unit.selection_box, scale+1)
  unit.max_health, unit.max_pursue_distance, unit.min_pursue_time = health, 100, 1200
  unit.corpse = (boss and 'big' or prefix) .. '-strafer-corpse'
  unit.graphics_set = torso(scale, tints.head_mask)
  local attack = unit.attack_parameters
  attack.ammo_type.action.action_delivery.projectile = projectile
  attack.damage_modifier = damage
  attack.cooldown, attack.range = math.max(1, 150 - damage*20), 28 + damage*2
  unit.ai_settings = {
    allow_try_return_to_spawner = false, destroy_when_commands_fail = false, size_in_group = 10,
    strafe_settings = {
      face_target = true, ideal_distance = 25 + damage, ideal_distance_importance = 0.25,
      ideal_distance_importance_variance = 0.1, ideal_distance_tolerance = 2.5,
      ideal_distance_variance = 1 + damage, max_distance = 33 + damage*2
    }
  }
  unit.resistances = {
    {type = 'physical', decrease = 4, percent = 20 + scale*10},
    {type = 'laser', percent = 30 + scale*10}, {type = 'poison', percent = 100}
  }
  unit.absorptions_to_join_attack = {pollution = 15 + damage*5}
  local leg = leg_prototype(prefix .. 'cyborg_strafer-pentapod-leg', scale, speed, tints, unit.resistances)
  unit.spider_engine = engine(leg.name, scale)
  data:extend({leg, unit})
end

local function palette(r, g, b, small)
  return {
    head_mask = {r=r, g=g, b=b}, mask = {201,130,255,200}, body = {201,228,255,255},
    mask_thigh = small and {173,156,240,255} or {223,251,121,255}
  }
end

function make_basic_cyborg_strafers()
  make_cyborg_strafer('small', 1, 2000, 1, 1, palette(0.4, 0.3, 0.9, true))
  make_cyborg_strafer('medium', 1.25, 5000, 2, 1.5, palette(0.2, 0.6, 0.5))
  make_cyborg_strafer('big', 1.6, 10000, 3, 2.5, palette(0.6, 0.2, 0.7))
end

function make_cyborg_strafer_bosses()
  for level = 1, 10 do
    make_cyborg_strafer('boss-' .. level, 1.7 + level/20, 15000*level, 3 + level/8, 2 + level/5,
      palette(1-level/10, 0.6-level/20, level/10), {'', {'entity-name.cyborg_strafer-boss'}, ' ', tostring(level)})
  end
end
