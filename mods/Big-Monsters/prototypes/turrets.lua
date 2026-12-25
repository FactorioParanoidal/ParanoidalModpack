require('prototypes.values')
require('__mferrari_lib__/prototypes/worms')
require('__mferrari_lib__/prototypes/bosses_projectiles')

-- All three are event-only. RSO disables map placement for the other worms;
-- inheriting autoplace here would make the giant worms occupy their spots.
local function register(name, scale, tint, health, range, stream, damage, evolution, help, with_loot)
  local kit = make_new_worm{
    name = name, scale = scale, tint = tint, max_health = health * mf_hp_multiplier,
    resistances = acid_resistances, range = range, stream = stream, damage = damage * mf_dmg_multiplier,
    call_for_help_radius = help
  }
  kit.worm.build_base_evolution_requirement = evolution
  kit.worm.autoplace = nil
  if with_loot then kit.worm.loot = get_mf_Loot() end
  data:extend({kit.worm, kit.corpse1, kit.corpse2})
end

register('maf-behemoth-worm-turret', 2.2, {r=0.64, g=0.88, b=0.90, a=1},
  400000, 48, 'bm-acid-stream', 110, 0.93, 90, false)
register('maf-colossal-worm-turret', 3.3, {r=0.94, g=0.98, b=0.90, a=1},
  800000, 50, 'maf-area-acid-projectile-purple', 150, 0.97, 90, true)
register('bm-worm-boss-acid-shooter', 3.5, {r=0, g=1, b=0},
  1200000, 60, 'maf-area-acid-projectile-purple', 200, 1, 120, true)
