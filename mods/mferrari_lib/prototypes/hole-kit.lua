-- Shared by the library's optional holes and the Big Monsters invasion.
-- Loading this module alone must not register the other mod's entities.
local hit = require('__base__/prototypes/entity/hit-effects')
local decorative = require('__base__/prototypes/decorative/decorative-trigger-effects')
local M = {}

local function spawn_table()
  local result = {
    {'small-biter', {{0, 0.3}, {0.25, 0.3}, {0.35, 0}}},
    {'small-spitter', {{0.25, 0.3}, {0.5, 0.3}, {0.7, 0}}},
    {'medium-biter', {{0.30, 0}, {0.50, 0.3}, {0.60, 0}}},
    {'medium-spitter', {{0.4, 0}, {0.5, 0.3}, {0.6, 0}}},
    {'big-spitter', {{0.59, 0}, {0.6, 0.4}, {0.7, 0}}},
    {'big-biter', {{0.59, 0}, {0.6, 0.3}, {0.7, 0}}},
    {'behemoth-biter', {{0.69, 0}, {0.9, 0.4}}},
    {'behemoth-spitter', {{0.69, 0}, {0.9, 0.4}}}
  }
  if mods.Arachnids_enemy then
    local function arachnid(id, points)
      local name = 'arachnid-' .. id .. '-unit'
      if data.raw.unit[name] then result[#result+1] = {name, points} end
    end
    arachnid('biter-drone', {{0, 0.3}, {0.6, 0}})
    arachnid('biter-warrior', {{0.2, 0}, {0.6, 0.3}, {0.7, 0.1}})
    arachnid('biter-tiger', {{0.5, 0}, {1, 0.4}})
    arachnid('biter-royalwarrior', {{0.9, 0}, {1, 0.3}})
    arachnid('spitter-smallspitter', {{0.25, 0}, {0.5, 0.3}, {0.7, 0}})
    arachnid('spitter-mediumspitter', {{0.4, 0}, {0.7, 0.3}, {0.9, 0.1}})
    arachnid('spitter-bigspitter', {{0.5, 0}, {1, 0.4}})
    arachnid('spitter-behemothspitter', {{0.9, 0}, {1, 0.3}})
    arachnid('biter-leviathan', {{0.965, 0}, {1, 0.03}})
  end
  return result
end

function M.animation(collapse)
  return {{layers = {{
    filename = '__base__/graphics/entity/worm/worm-hole-collapse.png', width = 330, height = 298,
    shift = util.by_pixel(5, -14.5), scale = 0.5, direction_count = 1,
    line_length = collapse and 5 or 1, frame_count = collapse and 20 or 1,
    animation_speed = not collapse and 0.18 or nil
  }}}}
end

function M.build(name, corpse_name)
  local corpse = table.deepcopy(data.raw.corpse['biter-spawner-corpse'])
  corpse.name = corpse_name
  corpse.decay_animation = nil
  corpse.dying_speed = 0.02
  corpse.final_render_layer = 'lower-object-above-shadow'
  corpse.animation = M.animation(true)
  corpse.time_before_removed = 10 * 60 * 60
  local hole = table.deepcopy(data.raw['unit-spawner']['biter-spawner'])
  hole.name, hole.corpse = name, corpse_name
  hole.time_to_capture, hole.captured_spawner_entity, hole.autoplace = 0, nil, nil
  hole.collision_box = {{-1.5, -1.3}, {1.5, 1.3}}
  hole.selection_box = {{-1.5, -1.3}, {1.5, 1.3}}
  hole.shooting_cursor_size = 4
  hole.damaged_trigger_effect, hole.dying_explosion = hit.rock(), nil
  hole.dying_trigger_effect = decorative.huge_rock()
  hole.result_units = spawn_table()
  hole.graphics_set = {animations = M.animation(false)}
  return hole, corpse
end

return M
