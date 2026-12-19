-- MFerrari boss nests and the ten paired biter/spitter levels.
local sounds = require('__base__/prototypes/entity/sounds')
require('__base__/prototypes/entity/spawner-animation')
require('__mferrari_lib__/prototypes/bosses_projectiles')
require('__mferrari_lib__/prototypes/unit_functions')
require('__mferrari_lib__/prototypes/loot')
require('__mferrari_lib__/proto')
local colors = require('__mferrari_lib__/colors')
local resistances = require('__mferrari_lib__/prototypes/resistances')
local level_icons = require('__mferrari_lib__/prototypes/level-icon')
local attacks = require('__mferrari_lib__/prototypes/boss-attack')
local hp, exponent, damage = mf_hp_multiplier or 1, mf_hp_variant or 1, mf_dmg_multiplier or 1
local loot = get_mf_Loot()
local nests = data.raw['unit-spawner']
local weakness = {'physical', 'fire', 'laser', 'electric', 'explosion'}

local function register(prototype)
  if not data.raw[prototype.type][prototype.name] then data:extend({prototype}) end
end

local function base_nest()
  local scale, tint = 3.4, {0.92, 0.54, 0, 0.5}
  local nest = table.deepcopy(nests['biter-spawner'])
  nest.name = 'maf-big-spawner'
  nest.icons = {{icon = '__base__/graphics/icons/biter-spawner.png', icon_size = 64, tint = table.deepcopy(tint)}}
  nest.max_health = 150000 * hp
  nest.dying_sound = {
    {filename = '__base__/sound/creatures/spawner-death-1.ogg', volume = 2},
    {filename = '__base__/sound/creatures/spawner-death-2.ogg', volume = 2}
  }
  nest.resistances = table.deepcopy(resistances.boss_fire_only)
  nest.healing_per_tick = 0.02
  nest.absorptions_per_second = {pollution = {absolute = 20, proportional = 0.01}}
  nest.corpse = 'maf-big-spawner-corpse'
  nest.dying_explosion = 'blood-explosion-huge'
  nest.loot = table.deepcopy(loot)
  nest.max_count_of_owned_units, nest.max_friends_around_to_spawn = 500, 300
  for _, field in ipairs({'collision_box', 'selection_box', 'map_generator_bounding_box'}) do
    if nest[field] then nest[field] = scale_box(nest[field], scale * 2) end
  end
  nest.spawning_spacing, nest.spawning_radius = 6, 18
  nest.result_units = {
    {'small-biter', {{0, 0.3}, {0.25, 0.3}, {0.5, 0}}},
    {'small-spitter', {{0.25, 0.3}, {0.4, 0.3}, {0.6, 0}}},
    {'medium-biter', {{0.3, 0}, {0.5, 0.3}, {0.7, 0}}},
    {'medium-spitter', {{0.4, 0}, {0.5, 0.3}, {0.7, 0}}},
    {'big-spitter', {{0.5, 0}, {1, 0.4}}}, {'big-biter', {{0.5, 0}, {1, 0.3}}},
    {'behemoth-biter', {{0.87, 0}, {1, 0.4}}}, {'behemoth-spitter', {{0.87, 0}, {1, 0.3}}}
  }
  nest.spawning_cooldown = {50, 15}
  nest.max_spawn_shift, nest.max_richness_for_spawn_shift = 0, 100
  nest.autoplace, nest.time_to_capture, nest.captured_spawner_entity = nil, nil, nil
  nest.call_for_help_radius = 250
  local corpse = {
    type = 'corpse', name = nest.corpse, hidden_in_factoriopedia = true,
    flags = {'placeable-neutral', 'placeable-off-grid', 'not-on-map'},
    icon = '__base__/graphics/icons/biter-spawner-corpse.png',
    collision_box = table.deepcopy(nest.collision_box), selection_box = table.deepcopy(nest.collision_box),
    selectable_in_game = false, dying_speed = 0.005, time_before_removed = 15 * 60 * 60,
    subgroup = 'corpses', order = 'c[corpse]-c[biter-spawner]', animation = {}, decay_animation = {},
    decay_frame_transition_duration = 6 * 60, final_render_layer = 'lower-object-above-shadow'
  }
  nest.graphics_set = {animations = {}}
  for i = 0, 3 do
    nest.graphics_set.animations[i+1] = spawner_idle_animation(i, tint)
    corpse.animation[i+1] = spawner_die_animation(i, tint)
    corpse.decay_animation[i+1] = spawner_decay_animation(i, tint)
  end
  hack_scale(nest.graphics_set, scale + 1.5)
  hack_scale(corpse, scale + 1.5)
  register(nest)
  register(corpse)
end

local function infected_ship()
  if nests.maf_infected_ship then return end
  local ship = table.deepcopy(nests['maf-big-spawner'])
  ship.name = 'maf_infected_ship'
  ship.corpse, ship.autoplace = nil, nil
  ship.icon = '__base__/graphics/icons/crash-site-spaceship.png'
  ship.icons = {{icon = ship.icon, icon_size = 64, tint = table.deepcopy(colors.lightgrey)}}
  ship.collision_box = {{-8.7, -3.3}, {6.9, 4.5}}
  ship.map_generator_bounding_box = table.deepcopy(ship.collision_box)
  ship.selection_box = table.deepcopy(ship.collision_box)
  ship.dying_explosion, ship.max_health = 'nuke-explosion', 10000
  ship.graphics_set = {
    animations = {{layers = {
      {filename = '__mferrari_lib__/graphics/entity/spaceship-infection.png', priority = 'very-low',
        width = 1228, height = 790, shift = util.by_pixel(-13, 34), dice_x = 4, dice_y = 3, scale = 0.5},
      {filename = '__base__/graphics/entity/crash-site-spaceship/spaceship-shadow.png', priority = 'very-low',
        width = 1340, height = 842, shift = util.by_pixel(-23, 50), dice_x = 5, dice_y = 4, scale = 0.5,
        draw_as_shadow = true}
    }}},
    integration = table.deepcopy(data.raw.container['crash-site-spaceship'].integration_patch)
  }
  ship.vehicle_impact_sound = sounds.generic_impact
  register(ship)
end

local function boss_nest()
  if nests['maf-big-boss-spawner'] then return end
  -- Only this copy spawns bosses. Do not slow down the ordinary nest.
  local nest = table.deepcopy(nests['maf-big-spawner'])
  nest.name = 'maf-big-boss-spawner'
  nest.max_friends_around_to_spawn = 2
  nest.spawning_cooldown = {4000, 2000}
  nest.max_spawn_shift, nest.spawning_radius, nest.spawning_spacing = 0, 40, 7
  nest.absorptions_per_second = {pollution = {absolute = 100, proportional = 0.005}}
  nest.result_units = {}
  local function include(name, level)
    nest.result_units[#nest.result_units + 1] = {name, {{level/10 - 0.05, 0}, {level/10, 0.05}}}
  end
  for k = 1, 10 do
    include('maf-boss-biter-' .. k, k)
    include('maf-boss-acid-spitter-' .. k, k)
    local armored = 'maf-boss-armoured-biter-' .. k
    if mods.ArmouredBiters and data.raw.unit[armored] then include(armored, k) end
  end
  register(nest)
end

local function make_variant(k, spitter, scale, tint1, tint2)
  local name = (spitter and 'maf-boss-acid-spitter-' or 'maf-boss-biter-') .. k
  -- The spelling of the existing biter corpse is part of the save contract.
  local corpse = (spitter and 'maf-boss-acid-spitter-corpse-' or 'maf-boss-bitter-corpse-') .. k
  local kind = spitter and 'spitter' or 'biter'
  if not data.raw.unit[name] then
    local unit = {
      type = 'unit', name = name, order = spitter and 'b-b-g' or 'b-b-d', subgroup = 'enemies',
      localised_name = {'', {'entity-name.maf-boss-' .. kind}, ' ', tostring(k)},
      icon = '__base__/graphics/icons/behemoth-' .. kind .. '.png', icon_size = 64,
      flags = {'placeable-player', 'placeable-enemy', 'placeable-off-grid', 'breaths-air', 'not-repairable'},
      max_health = (spitter and 30000 or 40000) * k^exponent * hp / exponent,
      healing_per_tick = spitter and 0.01 or 0.1 + k/100,
      collision_box = {{-0.4, -0.4}, {0.4, 0.4}}, selection_box = {{-3.4, -3.4}, {3.4, 3.4}},
      distraction_cooldown = 100, loot = table.deepcopy(loot), has_belt_immunity = true,
      vision_distance = (spitter and 80 or 50) + k, movement_speed = spitter and 0.07 + k/150 or 0.06 + k/100,
      distance_per_frame = spitter and 0.04 or 0.3, absorptions_to_join_attack = {pollution = spitter and 100 or 1},
      corpse = corpse, dying_explosion = spitter and 'blood-explosion-huge' or 'blood-explosion-big',
      running_sound_animation_positions = {2}, hide_resistances = false, ai_settings = {destroy_when_commands_fail = false},
      damaged_trigger_effect = table.deepcopy(data.raw.unit['behemoth-' .. kind].damaged_trigger_effect)
    }
    if spitter then
      unit.sticker_box = {{-0.4, -0.6}, {0.4, 0.2}}
      unit.min_pursue_time, unit.max_pursue_distance, unit.call_for_help_radius = 6 * 60, 30, 150
      unit.attack_parameters = spitter_attack_parameters{
        acid_stream_name = 'maf-area-acid-projectile-purple', range = 60 + k*2, min_attack_distance = 10,
        cooldown = 130 - k*3, damage_modifier = (12 + k*4) * damage, scale = scale, tint1 = tint1, tint2 = tint2, roarvolume = 2
      }
      unit.working_sound = sounds.spitter_calls_big(1)
      unit.dying_sound, unit.walking_sound = sounds.spitter_dying_big(1), sounds.spitter_walk_big(1)
      unit.water_reflection, unit.run_animation = spitter_water_reflection(scale), spitterrunanimation(scale, tint1, tint2)
    else
      unit.spawning_time_modifier = 8
      unit.attack_parameters = attacks.melee{
        range = 1.5 + k/2, cooldown = 45 - k, sound = sounds.biter_roars(2),
        animation = biterattackanimation(scale, tint1, tint2), damage = (100 + k*40) * damage,
        splash = (30 + k*5) * damage, radius = k+1, particles = 5
      }
      unit.working_sound = sounds.biter_calls_big(1.4)
      unit.dying_sound, unit.walking_sound = sounds.biter_dying_big(1), sounds.biter_walk_big(1.2)
      unit.water_reflection, unit.run_animation = biter_water_reflection(scale), biterrunanimation(scale, tint1, tint2)
    end
    local i = (k - 1) % #weakness + 1
    JB_Functions.Add_ALL_Damage_Resists_to_Unit_type(unit, 10 + k*2, weakness[spitter and #weakness + 1 - i or i])
    level_icons(unit, k)
    register(unit)
  end
  if not data.raw.corpse[corpse] then
    local size = spitter and 4 or 3
    local flags = {'placeable-neutral', 'placeable-off-grid', 'building-direction-8-way', 'not-on-map'}
    if not spitter then flags[#flags+1] = 'not-repairable' end
    local animate = spitter and add_spitter_die_animation or add_biter_die_animation
    register(animate(scale, tint1, tint2, {
      type = 'corpse', name = corpse, icon = '__base__/graphics/icons/big-' .. kind .. '-corpse.png', icon_size = 64,
      selection_box = {{-size, -size}, {size, size}}, selectable_in_game = false, subgroup = 'corpses', flags = flags,
      order = spitter and 'c[corpse]-b[spitter]-f[leviathan]' or 'c[corpse]-a[biter]-f[leviathan]',
      dying_speed = spitter and 0.01 or nil
    }))
  end
end

function make_bosses(k)
  local scale = 1.5 + k/3
  make_variant(k, false, scale, {r=k/20, g=k/30, b=1, a=0.9}, {r=0.2+k/20, g=0.1+k/30, b=0.6, a=0.8})
  make_variant(k, true, scale, {r=k/20, g=1-k/20, b=k/30, a=1}, {r=0.4+k/30, g=0.8-k/30, b=0.2, a=0.75})
end

base_nest()
infected_ship()
for k = 1, 10 do make_bosses(k) end
boss_nest()
