if not mods.ArmouredBiters then return end
require('__ArmouredBiters__/animation')
require('__mferrari_lib__/prototypes/unit_functions')
require('__mferrari_lib__/prototypes/loot')
local sounds = require('__base__/prototypes/entity/sounds')
local attacks = require('__mferrari_lib__/prototypes/boss-attack')
local hp, damage = mf_hp_multiplier or 1, mf_dmg_multiplier or 1
local weakness = {'physical', 'fire', 'laser', 'electric', 'explosion'}
local loot = get_mf_Loot()
local icon = '__ArmouredBiters__/graphics/icons/behemoth-armoured-biter.png'

function make_armoured_boss(k)
  local name, corpse = 'maf-boss-armoured-biter-' .. k, 'maf-boss-armoured-biter-corpse-' .. k
  local scale = 1.6 + k/4
  local tint1, tint2 = {r=0.7, g=0.43, b=0.34, a=1}, {r=0, g=1, b=0.4, a=1}
  if not data.raw.unit[name] then
    local unit = {
      type = 'unit', name = name, localised_name = {'', {'entity-name.maf-boss-biter'}, ' ', tostring(k)},
      order = 'b-b-d', icon = icon, icon_size = 32, subgroup = 'enemies',
      flags = {'placeable-player', 'placeable-enemy', 'placeable-off-grid', 'breaths-air', 'not-repairable'},
      max_health = 50000 * k * hp, spawning_time_modifier = 12, healing_per_tick = 0,
      collision_box = {{-0.4, -0.4}, {0.4, 0.4}}, selection_box = {{-3.4, -3.4}, {3.4, 3.4}},
      sticker_box = {{-0.6, -0.8}, {0.6, 0}}, call_for_help_radius = 100, distraction_cooldown = 100,
      min_pursue_time = 30 * 60, max_pursue_distance = 80,
      attack_parameters = attacks.melee{
        range = 2.2 + k/2, cooldown = 80 - k, sound = sounds.biter_roars_big(0.4),
        animation = armoredAttackBiter(scale, tint1, tint2), damage = (200 + k*30) * damage,
        splash = (40 + k*10) * damage, radius = scale, particles = 6
      },
      vision_distance = 50 + k, movement_speed = 0.03 + k/100, distance_per_frame = 0.2,
      absorptions_to_join_attack = {pollution = 1}, run_animation = armoredRunBiter(scale, tint1, tint2),
      corpse = corpse, dying_explosion = 'blood-explosion-big', working_sound = sounds.biter_calls_big(1.4),
      dying_sound = sounds.biter_dying_big(1), walking_sound = sounds.biter_walk_big(1.2),
      running_sound_animation_positions = {2}, hide_resistances = false, ai_settings = {destroy_when_commands_fail = false},
      damaged_trigger_effect = table.deepcopy(data.raw.unit['behemoth-biter'].damaged_trigger_effect),
      loot = table.deepcopy(loot), has_belt_immunity = true
    }
    JB_Functions.Add_ALL_Damage_Resists_to_Unit_type(unit, 15 + k*2, weakness[(k - 1) % #weakness + 1])
    data:extend({unit})
  end
  if not data.raw.corpse[corpse] then
    data:extend({add_biter_armoured_die_animation(scale, tint1, tint2, {
      type = 'corpse', name = corpse, icon = icon, icon_size = 32,
      selection_box = {{-3, -3}, {3, 3}}, selectable_in_game = false,
      subgroup = 'corpses', order = 'c[corpse]-a[biter]-a[small]',
      flags = {'placeable-neutral', 'placeable-off-grid', 'building-direction-8-way', 'not-repairable', 'not-on-map'}
    })})
  end
end

for k = 1, 10 do make_armoured_boss(k) end
