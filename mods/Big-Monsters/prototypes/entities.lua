require('prototypes.values')
local sounds = require('__base__/prototypes/entity/sounds')
local hit = require('__base__/prototypes/entity/hit-effects')
local holes = require('__mferrari_lib__/prototypes/hole-kit')
local attacks = require('__mferrari_lib__/prototypes/boss-attack')
local mark = require('__mferrari_lib__/prototypes/level-icon')
local colors = require('__mferrari_lib__/colors')
local hp, exponent, damage = mf_hp_multiplier, mf_hp_variant, mf_dmg_multiplier
local loot = get_mf_Loot()

local function tunnel()
  local result = table.deepcopy(data.raw.corpse['biter-spawner-corpse'])
  result.name = 'bm-large-tunnel'
  result.integration, result.decay_animation = nil, nil
  result.animation = {{layers = {{
    filename = '__Big-Monsters__/graphics/large-tunnel.png', width = 300, height = 300,
    frame_count = 1, direction_count = 1, shift = {0, 0}
  }}}}
  result.time_before_removed = 5 * 60 * 60
  return result
end

local function volcano()
  local nests = data.raw['unit-spawner']
  local result = table.deepcopy(nests['explosive-biter-spawner'] or nests['spitter-spawner'])
  result.name = 'bm-volcano'
  result.dying_explosion, result.corpse = 'nuke-explosion', nil
  result.max_health, result.autoplace = 10000 * hp, nil
  result.resistances = table.deepcopy(volcano_resistances)
  result.damaged_trigger_effect = hit.rock()
  result.time_to_capture, result.captured_spawner_entity = nil, nil
  local function layer(suffix, shadow)
    return {
      filename = '__Big-Monsters__/graphics/volcano' .. suffix .. '.png', line_length = 1,
      width = 300, height = 300, frame_count = 1, animation_speed = 0.18, direction_count = 1,
      draw_as_shadow = shadow, run_mode = 'forward-then-backward', shift = {0, 0}
    }
  end
  result.graphics_set = {animations = {{layers = {layer(''), layer('_shadow', true)}}}}
  return result
end

-- Use the same dimensions, tints and corpse names for a family at every level.
local red = {{r=0.9, g=0.1, b=0.1, a=1}, {r=0.88, g=0.24, b=0.24, a=0.9}}
local blue = {{r=0, g=0, b=1, a=1}, {r=0, g=0, b=0.7, a=0.8}}
local brown = {{r=0.6, g=0.5, b=0.1, a=1}, {r=0.5, g=0.4, b=0.1, a=0.7}}
local green = {{r=0, g=1, b=0, a=1}, {r=0.2, g=0.9, b=0.1, a=0.75}}
local families = {
  {
    name = 'maf-giant-fire-spitter', scale = 5, colors = red, resists = fire_resistances,
    corpse = 'maf-giant-fire-spitter-corpse', stream = 'mf-boss-fire-projectile-big',
    reach = 85, range_step = 1, help = 200, help_step = 2, calls = sounds.biter_calls
  },
  {
    name = 'maf-giant-acid-spitter', scale = 5, colors = green, resists = acid_resistances,
    corpse = 'maf-giant-acid-spitter-corpse', stream = 'maf-area-acid-projectile-purple',
    reach = 80, range_step = 2, help = 100, help_step = 10, calls = sounds.spitter_calls
  },
  {
    name = 'biterzilla1', scale = 5, colors = red, resists = fire_resistances, corpse = 'biterzilla-corpse',
    reach = 15, help = 80, help_step = 3, healing = 0, distraction = 200, speed = 0.04,
    vision = 45, vision_step = 3, damage = 600, splash = 30, splash_step = 5, radius = 6
  },
  {
    name = 'bm-motherbiterzilla', scale = 7, colors = green, resists = acidweak_resistances, corpse = 'bm-motherbzilla-corpse',
    reach = 16, help = 100, help_step = 0, healing = 0, distraction = 100, speed = 0.035,
    vision = 45, vision_step = 3, damage = 600, splash = 35, splash_step = 4, radius = 8
  },
  {
    name = 'biterzilla2', scale = 4, colors = blue, resists = energy_resistances, corpse = 'biterzilla-corpse2',
    hp_step = 200000, reach = 13, help = 80, help_step = 0, healing = 0.1, distraction = 300, speed = 0.08,
    vision = 45, vision_step = 1, damage = 500, splash = 40, splash_step = 5, radius = 5
  },
  {
    name = 'biterzilla3', scale = 6, colors = brown, resists = strong_resistances, corpse = 'biterzilla-corpse3',
    hp_base = 1600000, hp_step = 400000, reach = 17, help = 80, help_step = 1, healing = 0.1, distraction = 300, speed = 0.04,
    vision = 30, vision_step = 3, damage = 700, splash = 50, splash_step = 5, radius = 8
  }
}

-- Keep the existing public helper for data-stage consumers.
function make_biter_area_damage(amount, radius) return attacks.area(amount, radius, 8) end

local function giant(f, level, power)
  local kind = f.stream and 'spitter' or 'biter'
  local tint = table.deepcopy(f.colors)
  local unit = {
    type = 'unit', name = f.name .. level, localised_name = {'', {'entity-name.' .. f.name}, ' ' .. level},
    icon = '__base__/graphics/icons/behemoth-' .. kind .. '.png', icon_size = 64,
    flags = {'placeable-player', 'placeable-enemy', 'placeable-off-grid', 'breaths-air', 'not-repairable'},
    max_health = ((f.hp_base or 1000000) + power * (f.hp_step or 500000)) * hp / exponent,
    order = f.stream and 'b-b-g' or 'b-b-d', subgroup = 'enemies', resistances = table.deepcopy(f.resists),
    healing_per_tick = f.healing or 0.01, distraction_cooldown = f.distraction or 300,
    collision_box = {{-0.4, -0.4}, {0.4, 0.4}}, selection_box = {{-3.4, -3.4}, {3.4, 3.4}},
    loot = table.deepcopy(loot), has_belt_immunity = true, call_for_help_radius = f.help + level * f.help_step,
    movement_speed = (f.speed or 0.03) + level/100, absorptions_to_join_attack = {pollution = f.stream and 100 or 1},
    corpse = f.corpse, dying_sound = {{filename = '__Big-Monsters__/sounds/death-z.wav', volume = 2}},
    running_sound_animation_positions = {2}, ai_settings = {destroy_when_commands_fail = false},
    damaged_trigger_effect = table.deepcopy(data.raw.unit['behemoth-' .. kind].damaged_trigger_effect)
  }
  if f.stream then
    unit.sticker_box = {{-0.4, -0.6}, {0.4, 0.2}}
    unit.min_pursue_time, unit.max_pursue_distance = 6*60, 30
    unit.attack_parameters = spitter_attack_parameters{
      acid_stream_name = f.stream, range = f.reach + level*f.range_step, min_attack_distance = 10,
      cooldown = 100 - level*5, damage_modifier = (100 * (level+1)/2) * damage,
      scale = f.scale, tint1 = tint[1], tint2 = tint[2], roarvolume = 1
    }
    unit.vision_distance, unit.distance_per_frame = 100, 0.04
    unit.dying_explosion, unit.hide_resistances = 'blood-explosion-huge', false
    unit.working_sound, unit.walking_sound = f.calls(2), sounds.spitter_walk(2)
    unit.water_reflection = spitter_water_reflection(f.scale)
    unit.run_animation = spitterrunanimation(f.scale, tint[1], tint[2])
  else
    unit.spawning_time_modifier = 8
    unit.attack_parameters = attacks.melee{
      range = f.reach + level, cooldown = 20 - level, sound = sounds.biter_roars(2),
      animation = biterattackanimation(f.scale, tint[1], tint[2]), damage = (f.damage * (level+1)/2) * damage,
      splash = (f.splash + level*f.splash_step) * damage, radius = f.radius + level, particles = 8
    }
    unit.vision_distance, unit.distance_per_frame = f.vision + level*f.vision_step, 0.3
    unit.dying_explosion = 'blood-explosion-big'
    unit.working_sound, unit.walking_sound = sounds.biter_calls_big(1.4), sounds.biter_walk_big(1.2)
    unit.water_reflection = biter_water_reflection(f.scale)
    unit.run_animation = biterrunanimation(f.scale, tint[1], tint[2])
  end
  mark(unit, level)
  return unit
end

local function remains(f)
  local kind = f.stream and 'spitter' or 'biter'
  local size = f.stream and 4 or 3
  local animate = f.stream and add_spitter_die_animation or add_biter_die_animation
  local flags = {'placeable-neutral', 'placeable-off-grid', 'building-direction-8-way', 'not-on-map'}
  if not f.stream then flags[#flags+1] = 'not-repairable' end
  local tint = table.deepcopy(f.colors)
  return animate(f.scale, tint[1], tint[2], {
    type = 'corpse', name = f.corpse, icon = '__base__/graphics/icons/big-' .. kind .. '-corpse.png', icon_size = 64,
    selection_box = {{-size, -size}, {size, size}}, selectable_in_game = false, subgroup = 'corpses', flags = flags,
    order = f.stream and 'c[corpse]-b[spitter]-f[leviathan]' or 'c[corpse]-a[biter]-f[leviathan]',
    dying_speed = f.stream and 0.01 or nil
  })
end

-- Derive the five enemies from one prepared template. Keep the existing
-- launcher slots and regular ammunition; only the enemy's first launcher
-- accepts the optional mini-nukes. The player's launcher is never changed.
local spider = table.deepcopy(data.raw['spider-vehicle'].spidertron)
spider.factoriopedia_simulation = nil
spider.hide_resistances = false
spider.inventory_size = 1
spider.dying_explosion = 'small-atomic-explosion'
if data.raw.ammo['maf-small-atomic-rocket'] and spider.guns[1] == 'spidertron-rocket-launcher-1' then
  local launcher = table.deepcopy(data.raw.gun[spider.guns[1]])
  launcher.name = 'bm-spidertron-nuke-launcher'
  local attack = launcher.attack_parameters
  local categories = attack.ammo_categories or {attack.ammo_category}
  local special = data.raw.ammo['maf-small-atomic-rocket'].ammo_category
  local present = false
  for _, category in ipairs(categories) do if category == special then present = true end end
  if not present then categories[#categories+1] = special end
  attack.ammo_category, attack.ammo_categories = nil, categories
  data:extend({launcher})
  spider.guns[1] = launcher.name
end
for i = 1, 8 do
  local leg = table.deepcopy(data.raw['spider-leg']['spidertron-leg-' .. i])
  leg.name = 'maf-spidertron-water-leg-' .. i
  leg.collision_box = nil
  data:extend({leg})
  spider.spider_engine.legs[i].leg = leg.name
end
hack_tint(spider, table.deepcopy(colors.lightred), false)

function add_big_monsters(level)
  local power = level ^ exponent
  local batch = {}
  for i, family in ipairs(families) do batch[i] = giant(family, level, power) end
  local boss = table.deepcopy(spider)
  boss.name = 'bm-spidertron_' .. level
  boss.max_health = (50000 + power * 5000) * hp / exponent
  boss.localised_name = {'', {'entity-name.spidertron'}, ' ' .. level}
  mark(boss, level)
  batch[#batch+1] = boss
  data:extend(batch)
end
for level = 1, 5 do add_big_monsters(level) end
local hole, collapsed = holes.build('bm-spawner', 'bm-spawner-corpse')
data:extend({remains(families[2]), remains(families[1]), collapsed, hole, tunnel(), volcano(),
  remains(families[3]), remains(families[5]), remains(families[6]), remains(families[4])})
