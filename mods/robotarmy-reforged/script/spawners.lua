-- Droid assemblers and guard stations deploy droids: the deploy recipe consumes a droid item
-- and produces nothing; each Factorio 2.1 RecipeCraftedEvent supplies the exact unit
-- and paid recipe quality. The lifetime counter covers unobserved completions on upgrade
-- or if another mod removes raise_on_crafted. Quality modules have no
-- product to roll on, so they cannot raise the quality of droids.
--
-- When there is no room for more droids (assembler: too many droids around; guard station:
-- garrison full) the finished crafts wait and the machine is paused (disabled_by_script) until
-- they are deployed. Waiting droids of a machine that is removed are spilled as items.
--
-- spawner record (storage.spawners[unit_number]):
--   entity, station (bool), surface, position, finished (last products_finished),
--   unit / quality (fallback recipe), pending (FIFO in script/deployments.lua), observed (craft events),
--   garrison (guard stations: wanted garrison size),
--   rally = {x, y} and rally_objects (assemblers: rally point set by a player and its marks)
local shared = require("lib.shared")
local config = require("script.config")
local state = require("script.state")
local Squad = require("script.squad")
local compat = require("script.compat")
local droids = require("script.droids")
local util = require("script.util")
local queue = require("script.deployments")

local random, floor, min = math.random, math.floor, math.min
local direction = defines.direction
local deploy_to_unit = shared.deploy_to_unit
local unit_names = droids.names

local spawners = {}

--- Puts a droid into a squad (or only tracks it while Unit Control drives the units).
--- `station` is the guard station that spawned it; `manual` marks droids placed by a player.
function spawners.adopt(droid, station, manual)
  local unit_number = droid.unit_number
  if not state.track_unit(droid) then
    local current = storage.squads[storage.unit_squad[unit_number]]
    if current and current.surface_index == droid.surface_index and current.force == droid.force then return end
    if current then Squad.remove(current, unit_number, true) end
  end
  if compat.unit_control then return end
  local fd = state.force_data(droid.force)
  local squad
  if station then
    local id = fd.station_squad[station.unit_number]
    squad = id and storage.squads[id]
    if squad and (squad.surface_index ~= droid.surface_index or squad.force ~= droid.force) then
      state.release_garrison(fd, station.unit_number, Squad.MODE.assemble)
      squad = nil
    end
    if not squad then
      squad = Squad.create(fd, droid, Squad.MODE.guard, station.position)
      squad.station = station.unit_number
      fd.station_squad[station.unit_number] = squad.id
    end
  else
    squad = Squad.find_near(fd, droid.surface_index, droid.position, config.SQUAD_CHECK_RANGE, nil, true)
      or Squad.create(fd, droid)
  end
  Squad.add(squad, droid)
  if manual then
    squad.order.dirty = true
  end
end

--- Spawn point on the output side of an assembler, with the original random spread.
local function assembler_spawn_position(assembler, unit_name)
  local p = assembler.position
  local x, y = p.x, p.y
  local d = assembler.direction
  local offset = config.SPAWN_OFFSET
  if d == direction.east then x = x - offset
  elseif d == direction.north then y = y + offset
  elseif d == direction.south then y = y - offset
  elseif d == direction.west then x = x + offset
  end
  if d == direction.east then
    x = x + random() - random(0, 4)
  else
    x = x + random() + random(0, 4)
  end
  if d == direction.north then
    y = y + random() + random(0, 4)
  else
    y = y + random() - random(0, 4)
  end
  return assembler.surface.find_non_colliding_position(unit_name, {x, y}, 10, 0.5)
end

local function station_spawn_position(station, unit_name)
  return station.surface.find_non_colliding_position(unit_name, station.position, 20, 1)
end

--- How many more droids this spawner may deploy now.
local function room(record, fd)
  local entity = record.entity
  if record.station then
    if compat.unit_control then
      local n = entity.surface.count_entities_filtered({position = entity.position,
        radius = config.GUARD_HOME_RADIUS, name = unit_names, force = entity.force, limit = record.garrison})
      return record.garrison - n
    end
    local id = fd.station_squad[entity.unit_number]
    local squad = id and storage.squads[id]
    return record.garrison - (squad and squad.size or 0)
  end
  -- droids around the assembler, and around its rally point when that is elsewhere
  local h = config.NEARBY_DROIDS_HALF_SIZE
  local threshold = floor(fd.thresholds.hunt_size * config.ASSEMBLER_SPAWN_LIMIT_FACTOR)
  -- Counts above this threshold cannot permit a spawn. Keep the unlimited path
  -- for out-of-range legacy values rather than passing an invalid uint32 limit.
  local limit = threshold + 1
  if not (limit >= 1 and limit <= 4294967295) then limit = nil end
  local surface, force, position = entity.surface, entity.force, entity.position
  local function around(p, cap)
    return surface.count_entities_filtered({
      area = {{p.x - h, p.y - h}, {p.x + h, p.y + h}},
      name = unit_names,
      force = force,
      limit = cap,
    })
  end
  local nearby = around(position, limit)
  -- No rally count can reopen a full assembler area. The caller only uses positive room.
  if nearby > threshold then return 0 end
  local rally = record.rally
  if rally and math.max(math.abs(rally.x - position.x), math.abs(rally.y - position.y)) >= 2 * h then
    nearby = nearby + around(rally, limit and limit - nearby)
  end
  return threshold - nearby + 1
end

local function deploy(record, unit_name, quality)
  local entity = record.entity
  if not droids.is_droid[unit_name] then return false end
  local event_id = compat.unit_control and compat.spawn_event()
  if compat.unit_control and (not event_id or not entity.valid) then return false end
  if not (quality and prototypes.quality[quality]) then quality = "normal" end
  local choose = record.station and station_spawn_position or assembler_spawn_position
  local position = choose(entity, unit_name)
  if not position then return false end
  local droid = entity.surface.create_entity({
    name = unit_name,
    position = position,
    direction = direction.east,
    force = entity.force,
    quality = quality,
  })
  if not (droid and droid.valid) then return false end
  queue.consume(record)
  if droids.role[unit_name] == "miner" and prototypes.item[shared.miner_mine] then
    storage.mines[droid.unit_number] = shared.miner_mines -- the deploy recipe consumed them
  end
  if compat.unit_control then
    state.track_unit(droid)
    compat.unit_spawned(event_id, droid, entity)
  else
    spawners.adopt(droid, record.station and entity or nil, false)
  end
  if droid.valid then script.raise_script_built({entity = droid}) end
  return true
end

-- Keep the physical drop location, rally offset and force indices current,
-- including a move without a raised teleport event. Never move a garrison
-- across surfaces merely because its station was moved there.
function spawners.sync(record)
  local entity = record.entity
  if not entity.valid then return end
  local owner_changed = state.bind_structure(entity, Squad.MODE.assemble)
  local p, old = entity.position, record.position
  local surface_changed = entity.surface ~= record.surface
  if surface_changed or not record.surface_index then record.surface_index = entity.surface_index end
  if not owner_changed and not surface_changed and old.x == p.x and old.y == p.y then return end
  record.surface, record.position = entity.surface, p
  local fd = state.force_data(entity.force)
  local number = entity.unit_number
  if record.station then
    local id = fd.station_squad[number]
    local squad = id and fd.squads[id]
    if squad and squad.surface_index ~= entity.surface_index then
      state.release_garrison(fd, number, Squad.MODE.assemble)
    elseif squad then
      squad.home, squad.order.dirty = util.copy_position(p), true
    end
  else
    fd.threats[number] = nil
    local rally = record.rally
    if rally then
      local shifted = {x = p.x + rally.x - old.x, y = p.y + rally.y - old.y}
      if not spawners.set_rally(record, shifted) then spawners.set_rally(record, nil) end
    end
    for id in pairs(fd.retreats[number] or {}) do
      local squad = fd.squads[id]
      if squad then squad.order.dirty = true end
    end
  end
end

-- Do not infer this craft from an assembler's current circuit-selected recipe.
-- Even a bonus event must be discounted when reconciling the lifetime counter.
function spawners.on_crafted(record, event)
  local unit = deploy_to_unit[event.recipe]
  if not unit then return end
  record.observed = (record.observed or 0) + 1
  if not event.bonus then queue.append(record, unit, event.recipe_quality, 1) end
end

function spawners.collect_completed(record)
  local entity = record.entity
  if not entity.valid then return end
  spawners.sync(record)
  if record.held == nil then
    record.held = queue.size(record) > 0 and entity.disabled_by_script
  end
  local finished = entity.products_finished
  -- With complete event coverage, an interval belongs to the event stream
  -- alone. Its counter may be sampled on the other side of a callback. Keep
  -- the old reconciliation for the first legacy interval or missing events.
  local done = 0
  if not (record.event_accounting and state.deployment_events) then
    done = finished - record.finished - (record.observed or 0)
  end
  record.finished, record.observed = finished, nil
  record.event_accounting = state.deployment_events
  local recipe, quality = entity.get_recipe()
  local unit = recipe and deploy_to_unit[recipe.name]
  local quality_name = quality and quality.name or "normal"
  if done > 0 then
    -- Legacy, unobserved crafts can only be approximated. Never re-enqueue
    -- a craft that was already accounted for by its recipe event.
    queue.append(record, record.unit or unit, record.unit and record.quality or quality_name, done)
  end
  record.unit, record.quality = unit, quality_name
end

local function process(record)
  local entity = record.entity
  if not entity.valid then return end
  spawners.collect_completed(record)
  local first = queue.front(record)
  if first then
    local fd = state.force_data(entity.force)
    local allowance = min(room(record, fd), config.MAX_SPAWNS_PER_CHECK)
    for i = 1, allowance do
      if i > 1 then
        -- Built callbacks can move the station, remove it or fill the last slot.
        if not entity.valid or storage.spawners[entity.unit_number] ~= record then return end
        first = queue.front(record)
        if not first then break end
        spawners.sync(record)
        if room(record, state.force_data(entity.force)) <= 0 then break end
      end
      if not deploy(record, first[1], first[2]) then break end
    end
  end
  if not entity.valid or storage.spawners[entity.unit_number] ~= record then return end
  if queue.front(record) then
    if not entity.disabled_by_script then
      entity.disabled_by_script = true
      record.held = true
    end
  elseif record.held then
    entity.disabled_by_script = false
    record.held = false
  end
end
spawners.process = process

--- Round robin: every spawner is looked at once per SPAWNER_PERIOD ticks, spread evenly
--- over the ticks (fractional budget), instead of all of them on the same tick.
function spawners.on_tick()
  local count = storage.spawner_count
  if count <= 0 then return end
  local budget = (storage.spawner_budget or 0) + count / config.SPAWNER_PERIOD
  if budget < 1 then
    storage.spawner_budget = budget
    return
  end
  local list = storage.spawners
  local steps = floor(budget)
  storage.spawner_budget = budget - steps
  for _ = 1, min(steps, count) do
    local key = storage.spawner_cursor
    if not storage.spawner_cursor_pending then key = next(list, key) end
    if not key then key = next(list) end
    storage.spawner_cursor = key
    storage.spawner_cursor_pending = nil
    if not key then break end
    process(list[key])
  end
end

------------------------------------------------------------------------------------------
-- Rally point of a droid assembler: squads gather there instead of next to the output side.

local function clear_rally_marks(record)
  for _, object in pairs(record.rally_objects or {}) do
    if object.valid then object.destroy() end
  end
  record.rally_objects = nil
end

--- Sets (position) or clears (nil) the rally point. Returns false when it is too far away.
function spawners.set_rally(record, position)
  local entity = record.entity
  if not entity.valid or record.station then return false end
  if position and util.distance(position, entity.position) > shared.rally_range then return false end
  clear_rally_marks(record)
  record.rally = position and {x = position.x, y = position.y} or nil
  if position then
    local force = {entity.force}
    record.rally_objects = {
      rendering.draw_sprite({
        sprite = "virtual-signal/signal-map-marker",
        target = record.rally,
        surface = entity.surface,
        forces = force,
        only_in_alt_mode = true,
        x_scale = 1.2,
        y_scale = 1.2,
      }),
      rendering.draw_line({
        from = entity,
        to = record.rally,
        surface = entity.surface,
        forces = force,
        only_in_alt_mode = true,
        color = {r = 0.3, g = 0.8, b = 0.3, a = 0.5},
        width = 2,
        dash_length = 0.5,
        gap_length = 0.5,
      }),
    }
  end
  -- squads gathering here go to the new place
  local fd = storage.forces[entity.force.index]
  local set = fd and fd.retreats[entity.unit_number]
  for id in pairs(set or {}) do
    local squad = storage.squads[id]
    if squad then squad.order.dirty = true end
  end
  return true
end

--- A spawner was removed: its waiting droids drop as items where it stood.
function spawners.removed(record, number, force_index)
  if not record then return end
  clear_rally_marks(record)
  queue.spill(record, number, force_index)
end

return spawners
