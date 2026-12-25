-- Optional infantry nests. Building the boss variant must not change the
-- death effect of a regular nest that was already registered.
local path = '__mferrari_lib__/'
local function spawn_table(base, explosives)
  local kinds = {'melee', 'pistol_gunner', 'machine_gunner', 'laser', 'electric', 'rocket', 'flamethrower', 'grenade', 'sniper'}
  if explosives then kinds[10], kinds[11] = 'cluster_grenade', 'erocket' end
  local result = {}
  for level = 1, 10 do
    for i, kind in ipairs(kinds) do
      local offset = (i-1)/25
      local peak = (level-1)/18 + offset
      local points = {}
      if peak > 0.06 then points[#points+1] = {peak - 0.06, 0} end
      points[#points+1] = {peak, math.max(0.2 - offset/10, 0.01)}
      if peak + 0.1 < 1 and level < 10 then points[#points+1] = {peak + 0.1, 0} end
      result[#result+1] = {base .. '_' .. kind .. '_' .. level, points}
    end
  end
  return result
end

local function resistance(boss)
  local list
  if boss then
    list = {
      {type='fire', decrease=10, percent=10}, {type='physical', decrease=20, percent=60},
      {type='impact', decrease=20, percent=90}, {type='explosion', decrease=40, percent=60},
      {type='acid', decrease=10, percent=50}, {type='poison', percent=30},
      {type='laser', decrease=10, percent=50}, {type='electric', decrease=10, percent=50}
    }
  else
    list = {
      {type='physical', decrease=10, percent=40}, {type='acid', percent=40},
      {type='explosion', decrease=5, percent=25}, {type='laser', percent=40},
      {type='electric', percent=25}, {type='poison', percent=50},
      {type='fire', percent=100}, {type='impact', percent=100}
    }
  end
  if (mods.Cold_biters or mods.cold_biters) and data.raw['damage-type'].cold then
    list[#list+1] = {type='cold', percent=50}
  end
  return list
end

return function(base, hp, explosives)
  require('__mferrari_lib__/prototypes/flying_saucer_animation')
  local nest = table.deepcopy(data.raw['unit-spawner']['biter-spawner'])
  nest.name, nest.max_health = base .. '_spawner', 1000 * hp
  nest.flags[#nest.flags+1] = 'not-flammable'
  nest.icon, nest.icon_size, nest.icons = path .. 'graphics/entity/flying_saucer/flying_saucer_ico.png', 32, nil
  nest.corpse, nest.dying_explosion = nil, 'big-explosion'
  nest.damaged_trigger_effect = table.deepcopy(data.raw.reactor['nuclear-reactor'].damaged_trigger_effect)
  nest.healing_per_tick = 0.01
  nest.collision_box = {{-1, -1}, {1, 1}}
  nest.selection_box = {{-1, -7}, {1, -0.5}}
  nest.map_generator_bounding_box = {{-4.3, -3.5}, {4.3, 3.5}}
  nest.sticker_box, nest.hit_visualization_box = table.deepcopy(nest.selection_box), table.deepcopy(nest.selection_box)
  nest.shooting_cursor_size, nest.autoplace = 1, nil
  nest.graphics_set = {animations = flying_saucer_animation()}
  nest.max_count_of_owned_units, nest.max_friends_around_to_spawn = 4, 3
  nest.spawning_cooldown = {60*60, 60*30}
  nest.spawn_decoration, nest.spawn_decorations_on_expansion = nil, nil
  nest.absorptions_per_second = {pollution = {absolute = 50, proportional = 0.02}}
  nest.time_to_capture, nest.captured_spawner_entity = nil, nil
  nest.resistances = resistance(false)
  nest.working_sound = {sound = {{filename = path .. 'sounds/ufo.ogg', volume = 1}}}
  nest.dying_sound = nil
  nest.result_units = spawn_table(base, explosives)
  hack_scale(nest, 1.1)

  local scale = 3.2
  local boss = table.deepcopy(nest)
  hack_scale(boss, scale)
  boss.name, boss.max_health = base .. '_spawner_boss', 2000000 * hp
  boss.resistances = resistance(true)
  boss.collision_box = {{-3.5*scale, -2.5*scale}, {3.5*scale, 2.5*scale}}
  boss.selection_box = table.deepcopy(boss.collision_box)
  boss.map_generator_bounding_box = table.deepcopy(boss.collision_box)
  boss.sticker_box, boss.hit_visualization_box = table.deepcopy(boss.selection_box), table.deepcopy(boss.selection_box)
  boss.max_count_of_owned_units, boss.max_friends_around_to_spawn = 600, 400
  boss.call_for_help_radius, boss.spawning_radius = 300, 20
  boss.spawning_cooldown = {60*10, 60*3}
  boss.corpse, boss.dying_explosion = 'huge-scorchmark', 'nuke-explosion'
  data:extend({nest, boss})
end
