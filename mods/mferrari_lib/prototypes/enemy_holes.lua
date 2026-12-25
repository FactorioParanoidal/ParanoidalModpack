local kit = require('__mferrari_lib__/prototypes/hole-kit')
local hole, corpse = kit.build('mf-hole-spawner', 'mf-hole-corpse')
data:extend({hole, corpse, {
  type = 'simple-entity-with-owner', name = 'mf-diggy-hole',
  flags = {'player-creation', 'not-blueprintable', 'not-deconstructable', 'not-rotatable'},
  map_color = {r=1, g=0.5, b=0}, minable = {mining_time = 0.7}, max_health = 300,
  collision_box = {{-1.5, -1.3}, {1.5, 1.3}}, selection_box = {{-1.5, -1.3}, {1.5, 1.3}},
  collision_mask = {layers = {item=true, object=true, water_tile=true, is_object=true, is_lower_object=true}},
  selectable_in_game = false, random_animation_offset = false, animations = kit.animation(false),
  working_sound = {
    sound = {filename = '__base__/sound/wind/wind.ogg', volume = 0.8, audible_distance_modifier = 0.5},
    probability = 1
  },
  render_layer = 'floor', tile_width = 2, tile_height = 2
}})
