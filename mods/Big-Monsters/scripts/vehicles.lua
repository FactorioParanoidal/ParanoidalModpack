-- Only the enemy Spidertrons and flying saucers registered by Big Monsters.
local vehicles = {}
local ENGAGE, RANGE, PLAYER_RADIUS, LOCAL_RADIUS = 22, 36, 60, 50
local TURRETS = {'ammo-turret', 'electric-turret', 'fluid-turret', 'artillery-turret'}
local IS_TURRET = {}
for _, kind in ipairs(TURRETS) do IS_TURRET[kind] = true end
local NUKE = 'maf-small-atomic-rocket'
local LASER = 'flying-saucer-laser-ammo'

local function valid_target(state, entity)
  if not (entity and entity.valid and entity.destructible and entity.health) then return false end
  local id = entity.unit_number
  return not (id and state.ignore and (state.ignore[id] or 0) > game.tick)
end

local function current_target(spider, state)
  local target = state.target
  if valid_target(state, target) and target.surface == spider.surface and spider.force.is_enemy(target.force) then
    return target
  end
end

local function nearest(surface, state, query)
  local best, distance2
  for _, candidate in pairs(surface.find_entities_filtered(query)) do
    if valid_target(state, candidate) then
      local d = distance_squared(query.position, candidate.position)
      if not distance2 or d < distance2 then best, distance2 = candidate, d end
    end
  end
  return best
end

local function choose_target(spider, state, pos, enemies)
  local current = current_target(spider, state)
  if current and current.type == 'character' and distance_squared(pos, current.position) <= PLAYER_RADIUS^2 then
    return current
  end
  local force, surface = spider.force, spider.surface
  local forces = enemies[force.index]
  if not forces then
    forces = {}
    for _, other in pairs(game.forces) do
      if other ~= force and force.is_enemy(other) then forces[#forces+1] = other end
    end
    enemies[force.index] = forces
  end
  if #forces == 0 then return end
  local query = {position=pos, radius=PLAYER_RADIUS, type='character', force=forces}
  local candidate = nearest(surface, state, query)
  if candidate then return candidate end
  if current and IS_TURRET[current.type] and distance_squared(pos, current.position) <= LOCAL_RADIUS^2 then
    return current
  end
  query.type, query.radius = TURRETS, LOCAL_RADIUS
  candidate = nearest(surface, state, query)
  if candidate or current then return candidate or current end
  query.type, query.is_military_target = nil, true
  candidate = nearest(surface, state, query)
  if candidate then return candidate end
  candidate = surface.find_nearest_enemy{position=pos, max_distance=1500, force=force}
  if valid_target(state, candidate) then return candidate end
  query.is_military_target, query.radius, query.limit = nil, LOCAL_RADIUS*2, 300
  return nearest(surface, state, query)
end

local function reset_target(state, target)
  state.target, state.stuck, state.last_hp, state.last_dist = target, 0, nil, nil
end

local function move(spider, state, enemies)
  local pos = spider.position
  local target = choose_target(spider, state, pos, enemies)
  if target ~= state.target then reset_target(state, target) end
  if not target then
    spider.autopilot_destination = get_random_pos_near(pos, 30)
    return
  end
  local dest, hp = target.position, target.health
  local d = distance(dest, pos)
  -- Keep distance samples while circling too: orbiting a target immune to
  -- the weapons must not bind the boss to it for the rest of the game.
  if state.last_hp and hp >= state.last_hp and state.last_dist and d > state.last_dist - 1 then
    state.stuck = (state.stuck or 0) + 1
  else
    state.stuck = 0
  end
  state.last_hp, state.last_dist = hp, d
  if state.stuck >= 3 then
    if target.unit_number then
      local ignore = state.ignore or {}
      for id, until_tick in pairs(ignore) do if until_tick <= game.tick then ignore[id] = nil end end
      ignore[target.unit_number] = game.tick + 5*60*60
      state.ignore = ignore
    end
    reset_target(state, nil)
    spider.autopilot_destination = get_random_pos_near(pos, 30)
  elseif d <= ENGAGE + 8 then
    state.orbit = state.orbit or (math.random(2) == 1 and 1 or -1)
    local a = math.atan2(pos.y - dest.y, pos.x - dest.x) + state.orbit * 0.6
    spider.autopilot_destination = {x=dest.x + math.cos(a)*ENGAGE, y=dest.y + math.sin(a)*ENGAGE}
  else
    spider.autopilot_destination = get_pos_near_from_aproach(dest, pos, ENGAGE, 2)
  end
end

function vehicles.arm_saucer(spider)
  local ammo = spider.get_inventory(defines.inventory.spider_ammo)
  if ammo then ammo.insert{name=LASER, count=1} end
end

local function refill(spider, state, ammo, regular, explosive, nuclear)
  local fuel = spider.get_fuel_inventory()
  if fuel and fuel.get_item_count('solid-fuel') < 20 then fuel.insert{name='solid-fuel', count=20} end
  local added = 0
  -- Reserve the compatible launcher before loading ordinary rockets. The
  -- saucer has a laser instead, and must never carry nukes in its trunk.
  if storage.spidertron_nuke and not state.saucer and nuclear < 5 then
    added = ammo.insert{name=NUKE, count=5}
  end
  local heavy = get_evo_here(spider.surface) > 0.95
  if (heavy and explosive or regular) < 200 then
    added = added + ammo.insert{name=heavy and 'explosive-rocket' or 'rocket', count=400}
  end
  return added
end

function vehicles.update(spider, state, tick, enemies)
  if tick % 120 ~= 0 then return end
  local ammo = spider.get_inventory(defines.inventory.spider_ammo)
  local regular = ammo and ammo.get_item_count('rocket') or 0
  local explosive = ammo and ammo.get_item_count('explosive-rocket') or 0
  local nuclear = not state.saucer and ammo and ammo.get_item_count(NUKE) or 0
  local count = regular + explosive + nuclear
  -- Snapshot before refill and remember the actual inserted count. A reload
  -- in this interval must not masquerade as two seconds without a shot.
  local fired = state.ammo_prev and count < state.ammo_prev
  if tick % 240 == 0 then
    if ammo then count = count + refill(spider, state, ammo, regular, explosive, nuclear) end
    move(spider, state, enemies)
  end
  state.ammo_prev = count
  if fired or not spider.valid then return end
  local target = current_target(spider, state)
  if not target or distance_squared(target.position, spider.position) > RANGE^2 then return end
  spider.surface.create_entity{
    name=state.saucer and 'flying-saucer-laser-projectile' or 'explosive-rocket',
    position=spider.position, target=target, source=spider, force=spider.force, speed=state.saucer and 1 or 0.4
  }
end

return vehicles
