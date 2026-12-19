local definitions = {}
local function setting(kind, name, order, default, min, max, scope)
  definitions[#definitions+1] = {
    type = kind .. '-setting', name = name, order = order, default_value = default,
    minimum_value = min, maximum_value = max, setting_type = scope or 'runtime-global'
  }
end

-- The pack overrides some defaults in settings-final-fixes, not saved values.
setting('int', 'bm-event-days', 'a', 6, 0, 20)
local function threshold(name, order, default, max)
  setting('double', 'bm-' .. name .. '-min_evo', order, default, 0, max or 0.9)
end
threshold('invasion', 'b2', 0.1)
threshold('soldiers', 'b3', 0.05)
threshold('gleba-invaders', 'b4', 0.15, 0.8)
threshold('worms', 'b5', 0.7)
threshold('biterzilla', 'b6', 0.3)
threshold('spidertron', 'b7', 0.8)
threshold('volcano', 'b8', 0.6)
setting('double', 'bm-volcano-max_evo', 'b8b', 1, 0, 1)
threshold('demolisher', 'b8s', 0.8)
threshold('flying-saucer', 'b9', 0.8, 0.95)

local function chance(name, order, default, max, kind)
  setting(kind or 'int', 'bm-' .. name .. '-chance', order, default, 0, max or 80)
end
chance('swarm', 'c1', 100, 100)
setting('double', 'bm-swarm-max_evo', 'c1b', 1, 0.5, 1)
chance('invasion', 'c2', 30)
chance('soldiers', 'c3', 30)
chance('gleba-invaders', 'c3', 20)
chance('worms', 'c4', 40)
chance('biterzilla', 'c5a', 30)
chance('spidertron', 'c5b', 18)
chance('demolisher', 'c5s', 10)
chance('volcano', 'c6', 15)
chance('flying-saucer', 'c9', 12, 80, 'double')
setting('bool', 'bm-enable-silo-attack', 'd1', true)

setting('double', 'bm-enemy-hp-multiplier', 'm1a', 1, 0.2, 10, 'startup')
setting('double', 'bm-big-enemy-hp-multiplier', 'm1b', 1, 0.2, 10, 'startup')
setting('double', 'bm-big-enemy-hp-variant', 'm1c', 1, 0.2, 4, 'startup')
setting('double', 'bm-worm-enemy-hp-multiplier', 'm1d', 1, 0.2, 10, 'startup')
setting('double', 'bm-enemy-damage-multiplier', 'm2', 1, 0.5, 10, 'startup')

setting('bool', 'bm-show-alerts', 's1', true)
setting('bool', 'bm-play-sound-alert', 's1', true)
setting('bool', 'bm-show-cameras', 's2', true)
setting('bool', 'bm-allow-nuker', 's5', true)
setting('bool', 'bm-spidertron-nuke', 's6', false)
setting('int', 'bm-difficulty-level', 'u', 1, 1, 10)
chance('tree-events', 'w', 1, 100, 'double')
setting('bool', 'bm-spawn_near_nests', 'y', false)
setting('bool', 'bm-spawn_on_sa_planets', 'z', false)
setting('bool', 'bm-events-when-peaceful', 'z-peaceful', false)
setting('bool', 'bm_draggable_camera', 'c', false, nil, nil, 'runtime-per-user')
setting('int', 'bm_camera_size', 'c', 230, 230, 700, 'runtime-per-user')

data:extend(definitions)
