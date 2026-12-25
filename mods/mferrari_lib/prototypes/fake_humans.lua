-- MFerrari infantry, v2.7: vanilla and optional Mechanicus skin, elite
-- units, explosives, Tesla helpers and optional defenses.
require('__mferrari_lib__/proto')
require('__mferrari_lib__/prototypes/unit_functions')
require('__mferrari_lib__/prototypes/fake_humans-fire')
require('__mferrari_lib__/prototypes/fake_humans-turrets')
require('__mferrari_lib__/prototypes/human-attacks')
local colors = require('__mferrari_lib__/colors')
local level_icons = require('__mferrari_lib__/prototypes/level-icon')
local tile_sounds = require('__base__/prototypes/tile/tile-sounds')
local path = '__mferrari_lib__/'
local hp, damage = mf_hp_multiplier or 1, mf_dmg_multiplier or 1
local base = mf_fh_base_name or 'mf_fake_human'
local add_nuker, add_explosive = mf_fh_add_nuker, mf_fh_add_explosive
local skin = mf_fh_mechanicus_skin and mods.MechanicusMiniMAX and data.raw.character.Mechanicus_character_skin
local skin_corpse = skin and data.raw['character-corpse']['Mechanicus_character_skin-corpse']
local mechanicus = skin_corpse ~= nil and skin_corpse ~= false
local character = mechanicus and skin or data.raw.character.character
local icon = path .. 'graphics/icon/fake_human.png'

-- Historical shared data-stage helper, also used by third-party consumers.
function concat_lists(destination, source)
  for _, value in pairs(source) do destination[#destination+1] = value end
end

if not data.raw['ammo-category'].humanoid_ammo_category then
  data:extend({{type = 'ammo-category', name = 'humanoid_ammo_category', icon = icon, subgroup = 'ammo-category'}})
end
if not data.raw.beam['sniper-beam'] then
  local beam = table.deepcopy(data.raw.beam['laser-beam'])
  beam.name, beam.damage_interval, beam.random_target_offset = 'sniper-beam', 60*5, true
  beam.action, beam.working_sound = nil, nil
  hack_tint(beam, colors.yellow)
  hack_scale(beam, 0.5)
  data:extend({beam})
end

local remains = table.deepcopy(skin_corpse or data.raw['character-corpse']['character-corpse'])
if mechanicus then
  remains.icons = {{icon = '__MechanicusMiniMAX__/graphics/mechanicus-corpse.png', icon_size = 128}}
else
  remains.pictures = {layers = {remains.pictures[1].layers[1]}}
end
remains.selectable_in_game, remains.selection_box = false, nil
remains.render_layer, remains.armor_picture_mapping = 'remnants', nil
remains.subgroup, remains.time_to_live = 'corpses', 60*60*10

local function death_sounds(first, volume)
  return {
    {filename = path .. 'sounds/human_die_' .. first .. '.ogg', volume = volume},
    {filename = path .. 'sounds/human_die_' .. (first+1) .. '.ogg', volume = volume}
  }
end

-- Drop the biter's large animations once instead of copying and discarding
-- them for every combination of weapon, level and armor.
local template = table.deepcopy(data.raw.unit['medium-biter'])
template.run_animation, template.attack_parameters, template.icons = nil, nil, nil
template.icon, template.icon_size = icon, 64
template.flags = {'placeable-player', 'placeable-enemy', 'placeable-off-grid', 'breaths-air', 'not-repairable'}
template.affected_by_tiles, template.can_open_gates, template.has_belt_immunity = true, true, true
template.damaged_trigger_effect = {
  type = 'create-entity', entity_name = 'maf-blood-damaged-explosion-hit',
  offset_deviation = {{-0.5, -0.5}, {0.5, 0.5}}, damage_type_filters = 'fire'
}
template.dying_explosion, template.working_sound = 'maf-blood-explosion', nil
template.rotation_speed, template.hide_resistances = 0.05, false
template.ai_settings = {destroy_when_commands_fail = true}
template.running_sound_animation_positions = {5, 16}
template.walking_sound = tile_sounds.walking.sand
template.water_reflection = character.water_reflection
if mechanicus then template.icons = character.icons end

local function lights()
  return {
    {minimum_darkness = 0.3, intensity = 0.4, size = 15, color = {r=1, g=1, b=1}},
    {
      type = 'oriented', minimum_darkness = 0.3,
      picture = {filename = '__core__/graphics/light-cone.png', priority = 'extra-high', flags = {'light'}, scale = 2, width = 200, height = 200},
      shift = {0, -7}, size = 1, intensity = 0.6, color = {r=1, g=1, b=1}
    }
  }
end

local function register(prefix, kind, level, armor, color, scale, attack, health, resistance, weakness)
  local name = prefix .. '_' .. kind
  local id = name .. '_' .. level
  local boss = kind:find('boss', 1, true) ~= nil
  local unit = table.deepcopy(template)
  unit.name, unit.order = id, 'z-' .. name .. '-' .. level
  unit.localised_name = {'', {'entity-name.' .. name}, ' ', tostring(level)}
  unit.selection_box = scale_box(table.deepcopy(character.selection_box), scale)
  if character.sticker_box then unit.sticker_box = scale_box(table.deepcopy(character.sticker_box), scale) end
  unit.max_health = 180 * level * (health or 1) * hp
  local animations = character.animations[mechanicus and 1 or armor] or character.animations[1]
  unit.run_animation = table.deepcopy(animations.running)
  unit.attack_parameters = attack
  attack.animation = table.deepcopy(attack.ammo_category == 'melee' and animations.mining_with_tool or animations.idle_with_gun)
  level_icons(unit, level, boss and 'signal-skull' or nil)
  unit.absorptions_to_join_attack = {pollution = 10 + level*10}
  unit.movement_speed, unit.healing_per_tick = 0.04 + level/30, 0.01 + level/500
  unit.corpse = id .. '-corpse'
  unit.vision_distance = kind:find('sniper', 1, true) and 90 or 40
  unit.dying_sound = boss and death_sounds(3, 1) or death_sounds(1, 0.4)
  hack_tint(unit, table.deepcopy(color), kind ~= 'melee')
  if scale ~= 1 then hack_scale(unit, scale, mechanicus) end
  unit.light = lights()
  JB_Functions.Add_ALL_Damage_Resists_to_Unit_type(unit, resistance or level/2, weakness)

  local corpse = table.deepcopy(remains)
  corpse.name, corpse.order = unit.corpse, 'zzz-' .. name
  corpse.localised_name = {'entity-name.mf-fake-human-corpse', table.deepcopy(unit.localised_name)}
  if scale ~= 1 then hack_scale(corpse, scale, mechanicus) end
  hack_tint(corpse, table.deepcopy(color))
  data:extend({unit, corpse})
end

-- External callers can reuse the same weapon definition for several levels.
function create_fake_human(prefix, kind, level, armor, color, scale, attack, hp_mp)
  register(prefix, kind, level, armor, color, scale, table.deepcopy(attack), hp_mp)
end

local function regular(k)
  local armor = k >= 7 and 3 or k >= 4 and 2 or 1
  local function add(kind, tint, attack)
    register(base, kind, k, armor, tint, 1 + k/100, attack)
  end
  local bullet = (8 + 2*k) * damage
  local rocket = (1 + k/5) * damage
  add('melee', colors.white, mfFH_make_melee_attack(5 + k*2))
  add('pistol_gunner', colors.yellow, mfFH_make_smg_attack(bullet, 18+k, 20-k/2))
  add('machine_gunner', colors.brown, mfFH_make_smg_attack(bullet, 18+k, 2))
  add('sniper', colors.green, mfFH_make_sniper_attack((100+k*5)*damage, 70+k, 60*6, 'sniper-beam'))
  add('laser', colors.cyan, mfFH_make_beam_attack(rocket, 'laser-beam'))
  add('electric', colors.blue, mfFH_make_beam_attack((1+k/4)*damage, 'electric-beam'))
  add('rocket', colors.orange, mfFH_make_rocket_attack(rocket/3, 22+k, 60-k, 'rocket'))
  add('grenade', colors.lightgrey, mfFH_make_grenade_attack(k/5, 22+k, 120-k, 'grenade', 10))
  add('flamethrower', colors.red, make_flamethrower_attack(k/5*damage, 17+k, 40-k, 1))
  add('cannon', colors.orange, mfFH_make_cannon_attack('cannon-projectile', rocket, 30+k, 90-k))
  if add_explosive then
    add('cannon_explosive', colors.orange, mfFH_make_cannon_attack('explosive-cannon-projectile', rocket, 35+k, 90-k))
    add('cluster_grenade', colors.lightgreen, mfFH_make_grenade_attack(k/5, 22+k, 120-k, 'cluster-grenade', 10))
    add('erocket', colors.purple, mfFH_make_rocket_attack(rocket/3, 22+k, 60-k, 'explosive-rocket'))
  end
  if add_nuker then add('nuke_rocket', colors.pink, mfFH_make_rocket_attack(rocket, 40+k, 600, 'mf-small-atomic-rocket', 30)) end
end

local vulnerabilities = {'physical', 'laser', 'fire', 'explosion'}
local function elite(k)
  local scale = 1.5 + k/3
  local weakness = vulnerabilities[(k-1) % #vulnerabilities + 1]
  local function add(kind, tint, attack, health)
    register(base, 'boss_' .. kind, k, 3, tint, scale, attack, health or 200*k, 10 + k*2, weakness)
  end
  local bullet = (50+k*10)*damage
  local rocket = (1+k/5)*damage
  local heavy = (3+k/5)*damage
  add('machine_gunner', colors.brown, mfFH_make_smg_attack(bullet, 30+k, 2))
  add('pistol_gunner', colors.yellow, mfFH_make_smg_attack(bullet, 30+k, 20-k/2))
  add('sniper', colors.green, mfFH_make_sniper_attack((250+k*40)*damage, 89+k, 60*5, 'sniper-beam'))
  add('laser', colors.cyan, mfFH_make_beam_attack((18+k*2.5)*damage, 'laser-beam'))
  add('electric', colors.lightblue, mfFH_make_beam_attack((20+k*3)*damage, 'electric-beam'))
  add('rocket', colors.orange, mfFH_make_rocket_attack(rocket, 40+k, 60-k, 'rocket'))
  add('grenade', colors.lightgrey, mfFH_make_grenade_attack(3+k/5, 50+k, 120-k, 'grenade', 30))
  -- These two special weapons historically use the unboosted health curve.
  add('flamethrower', colors.red, make_flamethrower_attack(heavy, 55+k, 80-k, scale), 1)
  add('cannon_explosive', colors.orange, mfFH_make_cannon_attack('explosive-cannon-projectile', heavy, 50+k, 60-k))
  add('cluster_grenade', colors.lightgreen, mfFH_make_grenade_attack(3+k/5, 55+k, 120-k, 'cluster-grenade', 30))
  add('erocket', colors.purple, mfFH_make_rocket_attack(rocket, 40+k, 60-k, 'explosive-rocket', 30))
  if add_nuker then add('nuke_rocket', colors.pink, mfFH_make_rocket_attack(heavy, 50+k, 600, 'mf-small-atomic-rocket', 35), 1) end
end

for k = 1, 10 do regular(k) end
for k = 1, 10 do elite(k) end
register(base, 'ultimate_boss_cannon', 20, 3, colors.white, 3,
  mfFH_make_cannon_attack('explosive-cannon-projectile', 5*damage, 80, 20), 4000, 35)

if mf_fh_add_spawner then
  local build = require('__mferrari_lib__/prototypes/human-nests')
  build(base, hp, add_explosive)
end
if mf_fh_add_turrets ~= false then mf_fake_human_add_turrets(base, damage, hp) end
if add_nuker then add_nuker_warfare() end
