-- Optional ZombieHordeFaction integration (requires its vanilla-preserving mode).
if not mods.ZombieHordeFaction then return end
require('__mferrari_lib__/proto')
require('__mferrari_lib__/prototypes/loot')
local resistances = require('__mferrari_lib__/prototypes/resistances')
local melee = require('__mferrari_lib__/prototypes/inherited-melee')
local level_icons = require('__mferrari_lib__/prototypes/level-icon')
local colors = require('__mferrari_lib__/colors')
local path = '__ZombieHordeFaction__/graphics/icons/'
local hp = mf_hp_multiplier or 1
local damage = mf_boss_dmg_multiplier or mf_dmg_multiplier or 1
local nests = data.raw['unit-spawner']

local function tint_mask(animation, color)
  local mask = animation and animation.layers and animation.layers[2]
  if mask then mask.tint = table.deepcopy(color) end
end

local function make_zombie(kind, level)
  local source = data.raw.unit['behemoth-' .. kind .. '-zombie']
  if not source then return end
  local unit = table.deepcopy(source)
  local scale = level and 1.2 + level/5 or 1.1
  hack_scale(unit, scale)
  local attack = unit.attack_parameters
  unit.vision_distance = 50
  unit.resistances = melee.resistances(level or 1, true)
  unit.absorptions_to_join_attack = {pollution = 100}
  local color = level and colors.cyan or colors.purple
  tint_mask(attack.animation, color)
  tint_mask(unit.run_animation, color)
  if level then
    unit.name, unit.order = 'maf-boss-zombie-' .. level, 'b-a-k' .. level
    unit.icons = {{icon = path .. 'zombie-behemoth.png', icon_size = 64, tint = {r=0.1,g=0.9,b=0.9}, scale = 1.1}}
    level_icons(unit, level, 'signal_B')
    unit.localised_name = {'', {'entity-name.maf-boss-zombie'}, ' ', tostring(level)}
    unit.max_health = 100000 * level * hp
    unit.call_for_help_radius = 100 + level*6
    unit.ai_settings = {destroy_when_commands_fail = false}
    attack.range = 2 + level/3
    melee.upgrade(attack, {physical = 300 + level*50*damage}, (100 + level*30)*damage, (level+2)/2)
    unit.loot = get_mf_Loot()
  else
    unit.name = 'abomination-' .. kind .. '-zombie'
    unit.localised_name = {'entity-name.' .. unit.name}
    unit.icons = {{icon = path .. 'zombie-medium.png', icon_size = 64, tint = {r=0.9,g=0.2,b=0.9}, scale = 1.1}}
    unit.call_for_help_radius = 100
    if kind == 'biter' then
      unit.order, unit.max_health, attack.range = 'b-a-e', 80000, 2
      melee.upgrade(attack, {physical = 100*damage}, 100*damage, 2)
    else
      unit.order, unit.max_health = 'b-b-e', 60000
      attack.range, attack.min_attack_distance = 22, 11
      attack.damage_modifier = 90 * damage
      attack.cooldown, attack.cooldown_deviation = 100, 0.15
    end
  end
  melee.register(unit, scale, {'entity-name.mf-fake-human-corpse', table.deepcopy(unit.localised_name)})
  return unit.name
end

local function add_abomination(kind)
  local name = make_zombie(kind)
  local nest = nests[kind .. '-zombie-spawner']
  if not (name and nest) then return end
  local entries = nest.result_units
  -- Other integrations may already own the fifth entry.
  for _, entry in ipairs(entries) do
    if (entry.unit or entry[1]) == name then return end
  end
  entries[#entries+1] = {name, {{0.95, 0}, {1, 0.035}}}
end

local function make_nest()
  local original = nests['biter-zombie-spawner']
  if not original then return end
  local nest = table.deepcopy(original)
  nest.name, nest.order = 'boss-zombie-spawner', 'z-b-s'
  nest.localised_name = {'entity-name.' .. nest.name}
  nest.max_health, nest.healing_per_tick = 200000, 0.02
  if not nest.icons then nest.icons = {{icon = nest.icon, icon_size = nest.icon_size or 64, scale = 1.1}} end
  level_icons(nest, nil, 'signal_B')
  nest.resistances = table.deepcopy(resistances.boss_fire_only)
  nest.max_count_of_owned_units, nest.max_friends_around_to_spawn = 600, 300
  for _, field in ipairs({'collision_box', 'selection_box', 'map_generator_bounding_box'}) do
    if nest[field] then nest[field] = scale_box(nest[field], 3.4) end
  end
  nest.spawning_radius, nest.call_for_help_radius = 40, 250
  nest.dying_explosion, nest.loot, nest.autoplace = 'blood-explosion-huge', get_mf_Loot(), nil
  hack_scale(nest, 4.9)
  local entries = {}
  local function add(name, points)
    if data.raw.unit[name] then entries[#entries+1] = {name, table.deepcopy(points)} end
  end
  local function pair(size, points)
    add(size .. '-spitter-zombie', points)
    add(size .. '-biter-zombie', points)
  end
  pair('small', {{0, 0.3}, {0.3, 0}})
  pair('medium', {{0.1, 0}, {0.3, 0.3}, {0.35, 0.1}, {0.5, 0}})
  pair('big', {{0.25, 0}, {0.5, 0.4}, {0.7, 0}})
  pair('behemoth', {{0.45, 0}, {0.5, 0.3}, {0.8, 0}})
  pair('abomination', {{0.5, 0}, {0.6, 0.05}, {0.9, 0}})
  local thresholds = {0.6, 0.7, 0.8, 0.9, 0.95, 1}
  for i = 1, #thresholds-1 do
    add('maf-boss-zombie-' .. (2*i), {{thresholds[i], 0}, {thresholds[i+1], 0.03}})
  end
  if #entries == 0 then return end
  nest.result_units = entries
  if data.raw.corpse['zombie-spawner-corpse'] then nest.corpse = 'zombie-spawner-corpse' end
  melee.register(nest, 4.9, {'entity-name.boss-zombie-spawner-corpse'})
end

for level = 1, 10 do make_zombie('biter', level) end
add_abomination('biter')
add_abomination('spitter')
make_nest()
