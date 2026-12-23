local policy = require('scripts.policy')
local alerts = require('scripts.alerts')
local terrain = {}
local rocks = {'big-rock', 'huge-rock', 'big-sand-rock'}

function terrain.invasion(surface, position, players, evo, force, explicit)
  local amount = math.ceil(evo*20 + math.random(math.ceil(players/2)))
  local count = math.min(25, math.max(1, amount)) + storage.difficulty_level - 1
  local queue = storage.invasions
  queue[#queue+1] = {name='bm-spawner', surface=surface, position=position, quant=count,
    force=force, explicit=explicit}
  if evo > 0.8 and math.random(1, 2) == 1 then
    CallWormAttack(surface, position, math.ceil((count + storage.difficulty_level)/2), 0, 25)
  end
end

function terrain.invasions()
  local queue = storage.invasions
  if #queue == 0 then return end
  local allowed = {}
  -- Preserve the reverse placement order and one attempt per invasion.
  -- Compact in a second linear pass if a batch expires together.
  local expired = false
  for i = #queue, 1, -1 do
    local record = queue[i]
    local surface = record.surface
    -- Old queues have no force or explicit-surface flag. Their original
    -- surface suppression rules remain authoritative.
    if record.quant > 0 and surface and surface.valid
        and (not record.force or policy.accepts_queued(surface, record.force, record.explicit)) then
      local index = surface.index
      if allowed[index] == nil then allowed[index] = not policy.suppressed(surface) end
      if allowed[index] then
        local pos = surface.find_non_colliding_position(record.name, record.position, 200, 4)
        if pos then
          create_remnants_particles(surface, math.random(20,40), pos)
          local invader = surface.create_entity{name=record.name, position=pos, force=game.forces.enemy}
          if invader and invader.valid then storage.other_enemies[#storage.other_enemies+1] = invader end
        end
        record.quant = record.quant - 1
      else
        record.quant = 0
      end
    else
      record.quant = 0
    end
    if record.quant < 1 then expired = true end
  end
  if expired then
    local n = 0
    for i = 1, #queue do
      if queue[i].quant > 0 then n = n+1; queue[n] = queue[i] end
    end
    for i = #queue, n+1, -1 do queue[i] = nil end
  end
end

function terrain.pod(surface, position, force, evo)
  local large = evo > 0.7
  local name = large and 'mf-gleba-spawner' or 'mf-gleba-spawner-small'
  local pos = surface.find_non_colliding_position(name, get_random_pos_near(position, 20), 50, 1)
  if not pos then return end
  local pod = surface.create_entity{
    name=large and 'mf_alienpod_arrival_projectile_2' or 'mf_alienpod_arrival_projectile_1',
    position={pos.x + 5*RandomNegPos(), pos.y-60}, target=pos, force='enemy'
  }
  if not (pod and pod.valid) then return end
  alerts.send(force, 'bm-txt-gleba-invasion', 2)
  if storage.show_cameras then
    CreateCameraForForce(force, {object=pod, final_position=pos}, surface, nil, nil, 120, 0.25)
  end
end

function terrain.worms(surface, target, players, evo)
  local name = 'maf-behemoth-worm-turret'
  if evo > 0.9 then
    name = math.random(1, 2) == 1 and 'maf-worm-boss-fire-shooter' or 'bm-worm-boss-acid-shooter'
  elseif evo > 0.8 then
    name = 'maf-colossal-worm-turret'
  end
  local last
  for i = 1, math.min(4, 1 + math.floor(players/4)) + storage.difficulty_level - 1 do
    local pos = surface.find_non_colliding_position(name, target, 150, 1)
    if pos then
      create_remnants_particles(surface, math.random(30,60), pos)
      local worm = surface.create_entity{name=name, position=pos, force=game.forces.enemy}
      if worm and worm.valid then
        storage.other_enemies[#storage.other_enemies+1] = worm
        last = worm
      end
    end
  end
  if players > 2 then
    local count = math.min(25, math.max(1, math.ceil(evo*12 + math.random(math.ceil(players/2)))))
    CallWormAttack(surface, target, count + storage.difficulty_level - 1, 0, 20)
  end
  return last
end

local function fissure()
  return policy.space_age and prototypes.entity['big-demolisher-fissure-explosion'] and 'big-demolisher-fissure-explosion'
end

function terrain.volcano(surface, target, players)
  local pos = surface.find_non_colliding_position('bm-volcano', target, 200, 1)
  if not pos then return end
  surface.create_entity{name='nuke-explosion', position=pos, force=game.forces.enemy}
  local entity = surface.create_entity{name='bm-volcano', position=pos, force=game.forces.enemy}
  if not (entity and entity.valid) then return end
  local effect = fissure()
  if effect then surface.create_entity{name=effect, position=pos, force=game.forces.enemy} end
  local duration = 3600 + (players + storage.difficulty_level)*1200
  storage.bm_volcano[#storage.bm_volcano+1] = {volcano=entity, tiltick=game.tick+duration}
  return entity
end

function terrain.erupt(tick)
  local queue = storage.bm_volcano
  if #queue == 0 then return end
  local effect = fissure() or 'big-artillery-explosion'
  for i = #queue, 1, -1 do
    local entry = queue[i]
    local volcano = entry.volcano
    if not (volcano and volcano.valid) then
      table.remove(queue, i)
    else
      local surface, pos = volcano.surface, volcano.position
      pos.y = pos.y-4
      if surface.pollutant_type then surface.pollute(pos, 75) end
      surface.create_trivial_smoke{name='fire-smoke-on-adding-fuel', position=pos}
      surface.create_trivial_smoke{name='turbine-smoke', position=pos}
      if tick > entry.tiltick then
        table.remove(queue, i)
        volcano.die()
      else
        surface.create_entity{name=effect, position=pos, force=game.forces.enemy}
        local hit = get_random_pos_near(pos, 50)
        surface.create_entity{name='mf-cluster-fire-projectile-big', target=hit, position=hit,
          source=pos, force=game.forces.enemy, speed=4, move_stuck_players=true}
      end
    end
  end
end

function terrain.died(event)
  local volcano = event.entity
  if not (volcano and volcano.valid) then return end
  local surface, center, force = volcano.surface, volcano.position, game.forces.neutral
  surface.create_entity{name='huge-rock', position=center, force=force}
  for i = 1, 12 do
    local name = rocks[math.random(#rocks)]
    local pos = surface.find_non_colliding_position(name, center, 10, 1)
    if pos then
      surface.create_entity{name='big-artillery-explosion', position=pos, force=force}
      surface.create_entity{name=name, position=pos, force=force}
    end
  end
end

-- Maps predating the removal of autoplace contain non-event giants. The
-- raised destroy event also frees the turret count in Paranoidal-Rampant.
function terrain.remove_autoplaced()
  local names = {}
  for _, name in ipairs({'maf-behemoth-worm-turret', 'bm-worm-boss-acid-shooter'}) do
    if prototypes.entity[name] then names[#names+1] = name end
  end
  if #names == 0 then return end
  local keep = {}
  for _, entity in pairs(storage.other_enemies) do
    if entity.valid and entity.unit_number then keep[entity.unit_number] = true end
  end
  local count = 0
  for _, surface in pairs(game.surfaces) do
    for _, worm in pairs(surface.find_entities_filtered{name=names}) do
      if worm.valid and not keep[worm.unit_number] and worm.destroy{raise_destroy=true} then count = count+1 end
    end
  end
  if count > 0 then log('Big-Monsters: removed ' .. count .. ' giant worms placed by the map generator') end
end

return terrain
