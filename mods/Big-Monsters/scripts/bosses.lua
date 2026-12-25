local alerts = require('scripts.alerts')
local policy = require('scripts.policy')
local terrain = require('scripts.terrain')
local vehicles = require('scripts.vehicles')
local bosses = {}
local SPAWN_RADIUS = 64

-- Keep weapon order stable: the roll chooses among a prefix of each list.
local recruits = {'machine_gunner', 'laser', 'electric', 'melee', 'pistol_gunner'}
local soldiers = {'machine_gunner', 'laser', 'electric', 'sniper', 'grenade', 'flamethrower',
  'rocket', 'cannon', 'erocket', 'cluster_grenade', 'cannon_explosive', 'nuke_rocket'}
local leaders = {'machine_gunner', 'laser', 'electric', 'flamethrower', 'sniper', 'rocket', 'grenade',
  'erocket', 'cluster_grenade', 'cannon_explosive'}

local function soldier(evo)
  local names = evo > 0.17 and soldiers or recruits
  local count = names == recruits and #recruits or 4
  if evo > 0.96 and storage.allow_nuker then count = 12
  elseif evo > 0.75 then count = 11
  elseif evo > 0.60 then count = 8
  elseif evo > 0.30 then count = 6 end
  local level = math.min(10, math.max(1, math.ceil(evo*10)))
  return 'bm_fake_human_' .. names[math.random(count)] .. '_' .. level
end

local function leader(evo)
  local count = evo > 0.98 and 10 or evo > 0.96 and 7 or evo > 0.94 and 5 or 4
  local level = math.min(10, math.max(1, math.ceil(evo*100) - 90))
  return 'bm_fake_human_boss_' .. leaders[math.random(count)] .. '_' .. level
end

local function create_member(surface, name, pos)
  local entity = surface.create_entity{name=name, position=pos, force=game.forces.enemy}
  if entity and entity.valid then
    entity.ai_settings.allow_destroy_when_commands_fail = false
    return entity
  end
end

function bosses.squad(surface, spawn, players, evo, first, second, third)
  local count = math.min(10, math.max(2, math.ceil(evo*10 + math.random(math.ceil(players/2)))))
    + (storage.difficulty_level-1)*12
  local group, last
  local function recruit(name)
    local pos = surface.find_non_colliding_position(name, spawn, 100, 1)
    if not pos then return end
    local member = create_member(surface, name, pos)
    if not member then return end
    if not group or not group.valid then group = surface.create_unit_group{position=pos, force=member.force} end
    group.add_member(member)
    storage.other_enemies[#storage.other_enemies+1] = member
    last = member
  end
  for i = 1, count do recruit(soldier(evo)) end
  -- A squad escort is explicitly the entry-level variant, unlike a boss event.
  if evo > 0.91 and math.random(2) == 1 then recruit(leader(0)) end
  if group and group.valid then group_set_command(group, first, second, third) end
  return last
end

local giants = {'biterzilla1', 'biterzilla2', 'biterzilla3', 'maf-giant-acid-spitter',
  'maf-giant-fire-spitter', 'bm-motherbiterzilla'}
local giant_levels = {0.92, 0.94, 0.96, 0.98}
local saucer_levels = {0.70, 0.75, 0.80, 0.85, 0.90, 0.96, 0.98}
local function tier(evo, thresholds)
  for i = #thresholds, 1, -1 do if evo > thresholds[i] then return i+1 end end
  return 1
end

local function giant_name(surface, evo, ultimate)
  if evo < 0.9 and not ultimate then return get_random_lesser_boss(evo, surface) end
  local index = math.random(#giants + (storage.chances.soldiers.chance > 0 and 1 or 0))
  local base = giants[index]
  local name = base and base .. tier(evo, giant_levels) or leader(evo)
  -- Forced events used to consume the same selection draws, too.
  return ultimate and 'bm_fake_human_ultimate_boss_cannon_20' or name
end

local function track(entity, effect)
  storage.biterzillas[#storage.biterzillas+1] = {entity=entity, effect=effect}
end

local function place(surface, spawn, name)
  if not (name and prototypes.entity[name]) then return end
  local pos = surface.find_non_colliding_position(name, spawn, SPAWN_RADIUS, 1)
  if not pos then return end
  create_remnants_particles(surface, math.random(60, 100), pos)
  local entity = surface.create_entity{name=name, position=pos, force=game.forces.enemy}
  -- All five giant levels and the vehicles intentionally retain full health.
  if entity and entity.valid then return entity end
end

local function tunnel(surface, position)
  surface.create_entity{name='bm-large-tunnel', position=position, force=game.forces.neutral}
end

function bosses.giant(surface, spawn, players, evo, first, second, third, ultimate, force, explicit)
  local name = giant_name(surface, evo, ultimate)
  local entity = place(surface, spawn, name)
  if not entity then return end
  local group = surface.create_unit_group{position=entity.position, force=entity.force}
  entity.ai_settings.allow_destroy_when_commands_fail = false
  tunnel(surface, entity.position)
  group.add_member(entity)
  local effect
  if ultimate then effect = 'all_buff'
  elseif name:find('human', 1, true) then
    if evo > 0.6 and math.random(3) == 1 then effect = 'defender_capsules'
    elseif evo > 0.85 and math.random(3) == 1 then effect = 'grenade_launcher' end
  end
  track(entity, effect)
  if players > 1 and evo > 0.95 then
    if math.random(1, 2) == 1 then CallFrenzyAttack(surface, first)
    elseif storage.chances.invasion.chance >= math.random(100) then terrain.invasion(surface, first, players, evo, force, explicit) end
  end
  if group.valid then group_set_command(group, first, second, third) end
  return entity
end

function bosses.spidertron(surface, spawn, evo)
  local spider = place(surface, spawn, 'bm-spidertron_' .. tier(evo, giant_levels))
  if not spider then return end
  tunnel(surface, spider.position)
  local effect
  if evo > 0.6 and math.random(3) == 1 then effect = 'defender_capsules' end
  if evo > 0.85 and math.random(3) == 1 then effect = 'grenade_launcher' end
  track(spider, effect)
  return spider
end

function bosses.flying_saucer(surface, spawn, evo)
  local saucer = place(surface, spawn, 'maf_flying_saucer_' .. tier(evo, saucer_levels))
  if not saucer then return end
  vehicles.arm_saucer(saucer)
  track(saucer, evo > 0.8 and math.random(3) == 1 and 'defender_capsules' or nil)
  return saucer
end

function bosses.demolisher(surface, spawn, evo)
  local size = evo > 0.96 and 'big' or evo > 0.93 and 'medium' or 'small'
  local worm = place(surface, spawn, 'mf_' .. size .. '-demolisher')
  if not worm then return end
  local pos = worm.position
  tunnel(surface, pos)
  surface.create_entity{name='small-demolisher-trail-upper', position=pos, force=game.forces.neutral}
  surface.create_entity{name='small-demolisher-trail-lower', position=pos, force=game.forces.neutral}
  track(worm)
  return worm
end

-- A cache miss after load must depend only on prototype data and the same
-- quantised evolution, not on the time a particular peer filled the cache.
local children = {}
local function brood_units(surface, pos, force, evo)
  local nest = surface.find_entities_filtered{type='unit-spawner', force=force, position=pos, radius=160, limit=1}[1]
  local name, step = nest and nest.name or '', math.floor(evo*20)
  local levels = children[name]
  if not levels then levels = {}; children[name] = levels end
  if not levels[step] then
    local list = nest and get_units_for_evolution(step/20, nil, {name}) or {}
    if #list == 0 then list = get_units_for_evolution(step/20, nil, storage.vanilla_biter_spawners) end
    levels[step] = list
  end
  return levels[step]
end

local function brood(mother, human, extra)
  local surface, force, pos = mother.surface, mother.force, mother.position
  if surface.no_enemies_mode then return end
  local limit = human and (5 + storage.difficulty_level + extra*3) or 50
  local query = {force=force, type=human and 'unit' or nil, limit=limit+1,
    area={{pos.x-10, pos.y-10}, {pos.x+10, pos.y+10}}}
  if surface.count_entities_filtered(query) > limit then return end
  local count = (human and math.random(3 + extra) or math.random(2, 6)) + storage.difficulty_level - 1
  local commandable = mother.commandable
  local group = commandable and commandable.parent_group
  local evo = get_evo_here(surface)
  local list = not human and brood_units(surface, pos, force, evo)
  if list and #list == 0 then return end
  for i = 1, count do
    local name = human and soldier(evo) or list[math.random(#list)]
    local spot = surface.find_non_colliding_position(name, pos, human and 15 or 10, 1)
    if spot then
      if not human then surface.create_entity{name='bm-acid-splash-fire', position=spot, force=force} end
      local child = surface.create_entity{name=name, position=spot, force=force}
      if group and group.valid and child and child.valid and child.commandable then group.add_member(child) end
    end
  end
end

local function classify(state, entity)
  local name = entity.name
  local kind = false
  if name:find('motherbiterzilla', 1, true) then kind = 'mother'
  elseif name:find('biterzilla1', 1, true) then kind = 'fire'
  elseif name:find('biterzilla2', 1, true) then kind = 'electric'
  elseif name:find('human', 1, true) then kind = 'human' end
  state.kind = kind
  state.ultimate = name:find('bm_fake_human_ultimate_boss', 1, true) ~= nil
  state.saucer = name:find('flying_saucer', 1, true) ~= nil
  state.spider = entity.type == 'spider-vehicle'
end

local drones = {'destroyer', 'defender'}
local ordinary = {'explosive-rocket', 'grenade'}
local arsenal = {'explosive-rocket', 'grenade', 'mf-small-atomic-rocket', 'cluster-grenade'}
local function buff(entity, state)
  local effect = state.effect
  if (effect == 'defender_capsules' or effect == 'all_buff') and math.random(3) == 1 and not entity.surface.no_enemies_mode then
    entity.surface.create_entity{name=drones[math.random(#drones)], position=entity.position, target=entity, force=entity.force}
  end
  if (effect == 'grenade_launcher' or effect == 'all_buff') and math.random(5) == 1 then
    local enemy = entity.surface.find_nearest_enemy{
      position=entity.position, max_distance=effect == 'all_buff' and 60 or 35, force=entity.force
    }
    if enemy and enemy.valid and enemy.type ~= 'entity-ghost' and enemy.destructible and enemy.health then
      local weapons = state.ultimate and arsenal or ordinary
      entity.surface.create_entity{name=weapons[math.random(#weapons)], target=enemy, position=entity.position, force=entity.force, speed=0.4}
    end
  end
end

local function act(entity, state, tick, enemies)
  if state.kind == nil then classify(state, entity) end
  local kind = state.kind
  if kind == 'fire' and math.random(1, 4) == 1 then
    local hit = get_random_pos_near(entity.position, 5)
    entity.surface.create_entity{name='mf-cluster-fire-projectile-big', target=hit, position=hit, source=entity, force=entity.force, speed=1}
  elseif kind == 'electric' and math.random(3) == 1 then
    entity.surface.create_entity{name='electric-shock2', position=entity.position, force=entity.force}
  elseif kind == 'mother' and math.random(1, 4) == 1 then brood(entity, false, 0)
  elseif kind == 'human' and math.random(1, 40) == 1 then brood(entity, true, 0) end
  if not entity.valid then return end
  if state.saucer then entity.color = {r=math.random(), g=math.random(), b=math.random()} end
  if state.ultimate and math.random(1, 10) == 1 then brood(entity, true, 2) end
  if state.effect and entity.valid then buff(entity, state) end
  if state.spider and entity.valid then vehicles.update(entity, state, tick, enemies) end
end

function bosses.tick(tick)
  local list = storage.biterzillas
  if #list == 0 then return end
  local enemies = tick % 240 == 0 and {} or nil
  for i = #list, 1, -1 do
    local record = list[i]
    local entity = record.entity
    if entity and entity.valid then act(entity, record, tick, enemies) else table.remove(list, i) end
  end
end

function bosses.feasted(event)
  local corpse, attack = event.corpse, event.attack_target
  if not (corpse and corpse.valid and attack and attack.valid) then return end
  local surface = corpse.surface
  if policy.suppressed(surface) then return end
  local evo = get_evo_here(surface)
  local rule = storage.chances.biterzilla
  local elite = rule.min_evo <= evo and math.random(100) <= rule.chance*2
  local name = elite and leader(evo) or soldier(evo)
  local pos = surface.find_non_colliding_position(name, corpse.position, 30, 1)
  if not pos then return end
  if not elite then
    surface.create_entity{name=name, position=pos, force=game.forces.enemy}
    return
  end
  local owner = corpse.character_corpse_player_index
  local player = owner and game.get_player(owner)
  local boss = create_member(surface, name, pos)
  if not boss then return end
  track(boss)
  if player and player.valid then alerts.send(player.force, 'bm-txt-biterzilla', 3) end
end

return bosses
