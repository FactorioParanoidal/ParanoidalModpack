local policy = require('scripts.policy')
local alerts = require('scripts.alerts')
local bosses = require('scripts.bosses')
local terrain = require('scripts.terrain')
local soldiers = require('scripts.soldiers.director')
local events = {}

local terrain_events = {invasion=true, volcano=true, worms=true}
local advance = {biterzilla=true, gleba_invaders=true}
local distances = {demolisher=15, ultimate_boss=10}
local messages = {
  spidertron='bm-txt-spidertron', flying_saucer='bm-txt-ufo', demolisher='bm-txt-demolisher',
  biterzilla='bm-txt-biterzilla', ultimate_boss='bm-txt-ultimate_boss'
}
local tree_exclude = {biterzilla=true, volcano=true, spidertron=true, demolisher=true, flying_saucer=true, soldiers=true}

local function sample(chunk)
  return {x=chunk.x*32 + math.random(31), y=chunk.y*32 + math.random(31)}
end

-- Find the last occupied chunk and a gap in the generated part of the map.
-- One count per sampled chunk. The last occupied chunk is the final sample
-- in the candidate list; no separate copies or walk of the map are needed.
local function corner(surface, force, home, id)
  local direction = GetRandomVector()
  local local_event = id == 'swarm' or terrain_events[id]
  local gap = local_event and 1 or distances[id] or 4
  local cursor = {x=math.floor(home.x/32), y=math.floor(home.y/32)}
  local last = {x=cursor.x, y=cursor.y}
  local candidates = (terrain_events[id] or advance[id]) and {last} or nil
  local count, empty = 1, 0
  local left, right = {0, 0}, {0, 0}
  local query = {force=force, area={left, right}, limit=1}
  for i = 1, 600 do
    cursor.x, cursor.y = cursor.x + direction.x, cursor.y + direction.y
    if math.abs(cursor.x) > 2000 or math.abs(cursor.y) > 2000 or not surface.is_chunk_generated(cursor) then break end
    left[1], left[2] = cursor.x*32, cursor.y*32
    right[1], right[2] = left[1]+32, left[2]+32
    if surface.count_entities_filtered(query) > 0 then
      count, empty = count+1, 0
      last = {x=cursor.x, y=cursor.y}
      if candidates then candidates[count] = last end
    else
      empty = empty+1
      if empty >= gap then break end
    end
  end
  local first, spawn, second = sample(last)
  if empty >= gap then
    local point = sample(cursor) -- preserve the two draws for local events
    if not local_event then spawn = surface.find_non_colliding_position('rocket-silo', point, 100, 1) end
  end
  if candidates then
    second = sample(candidates[math.random(count)])
  elseif id == 'spidertron' then
    math.random(count) -- historical selection draw, no secondary attack
  end
  if spawn and storage.spawn_near_nests then spawn = get_pos_near_enemy_nest(surface, spawn, force) end
  return first, second, spawn
end

local function ground_event(id, surface, force, target, players, evo, disclose, explicit)
  if id == 'invasion' then
    terrain.invasion(surface, target, players, evo, force, explicit)
    alerts.send(force, 'bm-txt-invasion', 1, disclose and surface or nil, disclose and target or nil)
    if storage.show_cameras then CreateCameraForForce(force, target, surface, nil, nil, 120, 0.15) end
  elseif id == 'volcano' then
    alerts.entity(force, 'bm-txt-volcano', 2, terrain.volcano(surface, target, players))
  else
    alerts.entity(force, 'bm-txt-worm', 2, terrain.worms(surface, target, players, evo))
  end
end

local function mobile_event(id, surface, force, spawn, players, evo, first, second, home, explicit)
  if not spawn then return end
  if id == 'gleba_invaders' then
    terrain.pod(surface, spawn, force, evo)
  elseif id == 'biterzilla' or id == 'ultimate_boss' then
    local entity = bosses.giant(surface, spawn, players, evo, first, second, home, id == 'ultimate_boss', force, explicit)
    alerts.entity(force, messages[id], 3, entity)
  else
    alerts.entity(force, messages[id], 3, bosses[id](surface, spawn, evo))
  end
end

local function at_position(id, surface, force, pos, players, selected_evo)
  if id == 'swarm' then
    CallFrenzyAttack(surface, pos)
    alerts.send(force, 'bm-txt-swarm')
    return
  end
  local evo = selected_evo or get_evo_here(surface)
  if terrain_events[id] then
    local radius = id == 'invasion' and 60 or 50
    local target = surface.find_non_colliding_position('rocket-silo', get_random_pos_near(pos, 150), radius, 1)
    if target then ground_event(id, surface, force, target, players, evo, false) end
    return
  end
  local spawn = pos
  if advance[id] or id == 'ultimate_boss' then
    local enemy = surface.find_nearest_enemy{position=pos, max_distance=500, force=force}
    if not enemy then return end
    spawn = get_random_pos_near(enemy.position, 30)
  elseif storage.spawn_near_nests then
    spawn = get_pos_near_enemy_nest(surface, spawn, force)
  end
  mobile_event(id, surface, force, spawn, players, evo, pos)
end

local function enqueue(attacks, evo)
  local queue = storage.next_wave
  local now = game.tick
  if #queue == 0 then storage.bm_wave_due = now
  elseif storage.bm_wave_due then storage.bm_wave_due = math.min(storage.bm_wave_due, now) end
  local count = 2 + math.ceil(storage.difficulty_level) + math.floor(evo*6)
  for i = 0, count-1 do
    queue[#queue+1] = {tick=now + i*2400, event_name='swarm', attacks=attacks}
  end
end

local function for_surface(surface, requested, force_name, explicit)
  if not (surface and surface.valid) then return end
  local id, evo = requested, nil
  if not id then id, evo = policy.pick(surface) end
  if not id or policy.suppressed(surface) then return end
  evo = evo or get_evo_here(surface)
  local attacks = {}
  for _, name in ipairs(storage.player_forces) do
    local force = game.forces[name]
    if force and (not force_name or name == force_name) then
      local players = count_players_on_surface(surface, force)
      if players > 0 and id == 'soldiers' then
        soldiers.request(surface,force,players,evo,explicit)
      elseif players > 0 then
        local home = force.get_spawn_position(surface)
        local first, second, spawn = corner(surface, force, home, id)
        if id == 'swarm' then
          attacks[#attacks+1] = {surface=surface, target=first, force=force, explicit=explicit}
          alerts.send(force, 'bm-txt-swarm', 1, surface, first)
        elseif terrain_events[id] then
          ground_event(id, surface, force, second, players, evo, true, explicit)
        else
          mobile_event(id, surface, force, spawn, players, evo, first, second, home, explicit)
        end
      end
    end
  end
  if #attacks > 0 then enqueue(attacks, evo) end
end

function events.create(requested, surface_name, force_name)
  if not policy.supports(requested) then return end
  -- A named remote request may explicitly address an unregistered surface.
  -- Never ask the evolution API about a missing one (it defaults to Nauvis).
  if surface_name then
    local surface = game.get_surface(surface_name)
    if surface then for_surface(surface, requested, force_name, not in_list(storage.surfaces, surface.name)) end
    return
  end
  local names = {}
  for i = #storage.surfaces, 1, -1 do
    if not game.get_surface(storage.surfaces[i]) then table.remove(storage.surfaces, i) end
  end
  -- A remote callback can change the registry during delivery.
  for i, name in ipairs(storage.surfaces) do names[i] = name end
  for _, name in ipairs(names) do for_surface(game.get_surface(name), requested, force_name, false) end
end

-- Preserve FIFO order on equal deadlines and the one-wave-per-pass limit.
-- The optional scalar is only a wake-up hint: old unsorted arrays need no migration.
function events.wave(tick)
  local queue = storage.next_wave
  if #queue == 0 or (storage.bm_wave_due and tick < storage.bm_wave_due) then return end
  local index, due, next_due
  for i, wave in ipairs(queue) do
    if not due or wave.tick < due then
      next_due, due, index = due, wave.tick, i
    elseif not next_due or wave.tick < next_due then
      next_due = wave.tick
    end
  end
  if tick < due then storage.bm_wave_due = due; return end
  local wave = table.remove(queue, index)
  storage.bm_wave_due = next_due
  if wave.event_name ~= 'swarm' then return end
  local allowed = {}
  for _, attack in ipairs(wave.attacks) do
    local surface, force = attack.surface, attack.force
    -- Older records have no force. They retain the original location gate.
    if policy.accepts_queued(surface, force, attack.explicit) then
      local key = surface.index
      if allowed[key] == nil then allowed[key] = not policy.suppressed(surface) end
      if allowed[key] then CallFrenzyAttack(surface, attack.target, attack.limit, attack.multiplier) end
    end
  end
end

function events.clear_surface(surface)
  soldiers.cancel(surface)
  for i = #storage.invasions, 1, -1 do
    if storage.invasions[i].surface == surface then table.remove(storage.invasions, i) end
  end
  -- All waves of one event share the attack array.
  local seen = {}
  for i = #storage.next_wave, 1, -1 do
    local attacks = storage.next_wave[i].attacks
    if not seen[attacks] then
      seen[attacks] = true
      for j = #attacks, 1, -1 do
        if attacks[j].surface == surface then table.remove(attacks, j) end
      end
    end
    if #attacks == 0 then table.remove(storage.next_wave, i) end
  end
  storage.bm_wave_due = nil
end

local function compact(list)
  local n = 0
  for i = 1, #list do
    local entity = list[i]
    if entity and entity.valid then n = n+1; list[n] = entity end
  end
  for i = #list, n+1, -1 do list[i] = nil end
end

function events.silos(requested)
  if not policy.supports(requested) then return end
  local silos = storage.rocket_silos
  compact(silos)
  local selection, levels, players = {}, {}, {}
  for i = #silos, 1, -1 do
    local silo = silos[i]
    if silo.valid then
      local force, surface = silo.force, silo.surface
      if policy.registered(surface, force) then
        local by_force = players[surface.index]
        if not by_force then by_force = {}; players[surface.index] = by_force end
        local count = by_force[force.index]
        if not count then count = count_players_on_surface(surface, force); by_force[force.index] = count end
        if count > 0 then
          local id = selection[surface.index]
          if id == nil then
            id = requested
            if not id then id, levels[surface.index] = policy.pick(surface) end
            if id and policy.suppressed(surface) then id = false end
            selection[surface.index] = id or false
          end
          if id == 'soldiers' then
            soldiers.request(surface,force,count,levels[surface.index],false,silo)
          elseif id then
            at_position(id, surface, force, silo.position, count, levels[surface.index])
          end
        end
      end
    end
  end
end

function events.track_silo(entity, newly_built)
  if not (entity and entity.valid) or entity.type == 'entity-ghost' then return end
  if not add_list(storage.rocket_silos, entity) then return end
  if newly_built and storage.enable_silo_attack and policy.registered(entity.surface, entity.force)
      and not policy.suppressed(entity.surface) then
    CallFrenzyAttack(entity.surface, entity, nil, 1.5)
  end
end

function events.mined(event)
  local tree = event.entity
  if not (tree and tree.valid) then return end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end
  local surface, force = tree.surface, player.force
  if not policy.registered(surface, force) or math.random() >= storage.tree_events_chance then return end
  local id, evo = policy.pick(surface, tree_exclude)
  if id and not policy.suppressed(surface) then
    at_position(id, surface, force, tree.position, math.max(1, count_players_on_surface(surface, force)), evo)
  end
end

function events.minute(event)
  local tick = event.tick
  compact(storage.other_enemies)
  if storage.days > 0 and storage.next_event <= tick then
    events.create()
    storage.next_event = tick + storage.days*(7 + math.random(-2,2))*3600
  end
  if storage.days > 0 and storage.enable_silo_attack and storage.next_silo_event <= tick then
    events.silos()
    storage.next_silo_event = tick + storage.days*(7 + math.random(-4,-2))*3600
  else
    compact(storage.rocket_silos)
  end
end

return events
