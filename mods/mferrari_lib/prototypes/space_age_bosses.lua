if not mods['space-age'] then return end
require('__mferrari_lib__/proto')
require('__mferrari_lib__/prototypes/loot')
local melee = require('__mferrari_lib__/prototypes/inherited-melee')
local level_icons = require('__mferrari_lib__/prototypes/level-icon')
local hp, curve, multiplier = mf_hp_multiplier or 1, mf_hp_variant or 1, mf_dmg_multiplier or 1

function make_wriggler_boss(name, level, scale)
  local unit = table.deepcopy(data.raw.unit['big-wriggler-pentapod'])
  hack_scale(unit, scale)
  unit.name = name
  unit.localised_name = {'', {'entity-name.maf-wriggler-boss'}, ' ', tostring(level)}
  unit.factoriopedia_simulation = nil
  unit.max_health = 40000 * level^curve * hp / curve
  unit.loot = get_mf_Loot()
  unit.healing_per_tick = 0.1 + level/100
  unit.collision_box = {{-0.7, -0.7}, {0.7, 0.7}}
  local extent = 1.2 * (1 + level/30)
  unit.selection_box = {{-extent, -extent}, {extent, extent}}
  unit.distraction_cooldown, unit.has_belt_immunity = 100, true
  unit.resistances = melee.resistances(level, false)
  local attack = unit.attack_parameters
  attack.cooldown, attack.range = 45 - level*2, 1.5 + level/2
  local half = (100 + level*40) * multiplier / 2
  melee.upgrade(attack, {physical = half, poison = half}, 30 + level*5, level + 1)
  level_icons(unit, level)
  melee.register(unit, scale, {'', {'entity-name.maf-wriggler-boss-corpse'}, ' ', tostring(level)})
end

for level = 1, 10 do
  make_wriggler_boss('maf-wriggler-boss-' .. level, level, 2 + level/10)
end
