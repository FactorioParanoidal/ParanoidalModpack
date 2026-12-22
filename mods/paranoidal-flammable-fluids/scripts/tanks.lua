-- Overheating storage tanks. A tank with flammable fluid caught by fire burns for
-- flo-tank-burn-time seconds; from the half on it pours thick black smoke. Unless it is drained
-- (or removed) in time, it explodes and throws long fires over the whole perimeter.
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.tanks = M

function M.is_tank(entity)
  return entity.type == "storage-tank" and FO.fluids.capacity(entity) >= C.TANK_MIN_CAPACITY
end

function M.is_burning(entity)
  local id = entity.unit_number
  return id ~= nil and storage.tanks ~= nil and storage.tanks[id] ~= nil
end

local function forget(id)
  local tanks = storage.tanks
  tanks[id] = nil
  if next(tanks) == nil then storage.tanks = nil end
end

function M.ignite(entity, cause, fuse_run, chain)
  if not entity.valid then return end
  local id = entity.unit_number
  if not id then return end
  local tanks = storage.tanks
  if tanks and tanks[id] then return end
  if not M.is_tank(entity) then return end
  local content = FO.fluids.measure(entity)
  if not content or content.energy < C.TANK_MIN_ENERGY then return end
  if FO.protection.entity(entity) then return end

  if not tanks then
    tanks = {}
    storage.tanks = tanks
  end
  local duration = settings.global["flo-tank-burn-time"].value * 60
  local tick = game.tick
  local ignition = FO.sched.next_ignition()
  if not fuse_run then fuse_run, chain = FO.core.current_fuse() end
  tanks[id] = { entity = entity, start = tick, finish = tick + duration, initial = content.energy, updates = 0,
    ignition = ignition, fuse_run = fuse_run, chain = chain, sampled = tick, alert_tick = tick + 60 }
  FO.alerts.tank(entity, duration, cause)
  FO.sched.schedule(1, { kind = "tank", id = id, ignition = ignition })
end

local function record(st, content, cause)
  local rec = FO.core.record(st.entity, content, true)
  rec.cause = cause
  -- A second incident can kill a tank already burning from another branch.
  if st.fuse_run then rec.fuse_run, rec.chain = st.fuse_run, st.chain end
  return rec
end

local function catastrophe(id, st, content)
  local entity = st.entity
  forget(id)
  FO.core.run(record(st, content, { "flo-cause.overheat" }), entity)
  FO.core.die_silently(entity) -- the explosion is done: its death must not explode volatile contents again
end

---Killed while burning: use the common explosion dispatch.
function M.burning_tank_died(entity, event)
  local st = storage.tanks[entity.unit_number]
  forget(entity.unit_number)
  if FO.protection.entity(entity) then return end
  local content = FO.fluids.measure(entity)
  if not content or (not content.volatile and content.energy <= C.MIN_ENERGY) then return end
  FO.core.dispatch(record(st, content, FO.core.cause_of(event)), entity)
end

local function update(task)
  local tanks = storage.tanks
  local st = tanks and tanks[task.id]
  if not (st and task.ignition and task.ignition == st.ignition) then return end
  local entity = st.entity
  if not entity.valid then -- mined or removed by a script
    forget(task.id)
    return
  end

  local content = FO.fluids.measure(entity)
  local energy = content and content.energy or 0
  if energy < math.max(C.TANK_MIN_ENERGY, st.initial * C.TANK_SAVED_FRACTION) then -- drained in time
    forget(task.id)
    FO.alerts.tank_saved(entity)
    FO.ach.near("flo-tank-saved", entity.surface, entity.position, 100)
    return
  end
  if FO.protection.entity(entity) then -- put out by a fire safety turret: no achievement
    forget(task.id)
    FO.alerts.tank_extinguished(entity)
    return
  end

  local tick = game.tick
  if not task.overheated then
    -- Rain slows the countdown, not the wait for an explosion slot after it has ended.
    -- The first update runs after one tick, later ones can be delayed by a backlog.
    -- Older saves lack sampled; approximate only that first interval by the old cadence.
    local elapsed = tick - (st.sampled or (st.updates == 0 and st.start or tick - C.TANK_UPDATE))
    st.sampled = tick
    local slowdown = FO.weather.slowdown(entity.surface)
    if slowdown > 1 then
      local delay = elapsed * (1 - 1 / slowdown)
      st.start = st.start + delay
      st.finish = st.finish + delay
    end
  end
  if task.overheated or tick >= st.finish then
    if FO.sched.take_explosion_budget() then
      catastrophe(task.id, st, content)
    else
      -- Keep the original ignition and live tank. The blast lane waits for a slot
      -- without repeatedly polling it; fuel, protection and ownership are rechecked.
      task.overheated = true
      FO.sched.schedule(1, task)
    end
    return
  end

  if tick >= (st.alert_tick or 0) then
    FO.alerts.refresh_tank(entity, st.finish - tick)
    st.alert_tick = tick + 60
  end

  local surface, box = entity.surface, entity.bounding_box
  for _ = 1, 2 do
    surface.create_entity { name = "flo-tank-fire", position = FO.fx.random_point(box, 0.6), force = "neutral" }
  end

  local half = st.start + (st.finish - st.start) / 2
  if tick >= half then
    local progress = (tick - half) / math.max(1, st.finish - half)
    for _ = 1, 3 + math.floor(6 * progress) do
      surface.create_trivial_smoke { name = "flo-black-smoke", position = FO.fx.random_point(box, 0.2) }
    end
    if not st.smoke then
      st.smoke = true
      FO.alerts.tank_smoke(entity, st.finish - tick)
    end
  end

  st.updates = st.updates + 1
  if st.updates % 4 == 0 then
    local pos = entity.position
    local radius = math.max(box.right_bottom.x - pos.x, box.right_bottom.y - pos.y)
    FO.fx.scan_hazards(surface, pos, radius + 6, entity, true)
  end
  if storage.tanks and storage.tanks[task.id] == st then FO.sched.schedule(C.TANK_UPDATE, task) end
end

FO.sched.register("tank", update)

---Put a burning tank out (water): the overheating stops, the fluid stays.
function M.extinguish(entity)
  local tanks = storage.tanks
  local id = entity.unit_number
  if not (tanks and id and tanks[id]) then return false end
  forget(id)
  FO.alerts.tank_extinguished(entity, true)
  return true
end

---Burning tanks reaching into radius of a spot; puts them out, returns their number.
function M.extinguish_area(surface_index, position, radius)
  local tanks = storage.tanks
  if not tanks then return 0 end
  local count = 0
  for _, st in pairs(tanks) do
    local entity = st.entity
    -- Extinguishing only removes the current key from this table.
    if FO.fx.in_reach(entity, surface_index, position, radius) and M.extinguish(entity) then count = count + 1 end
  end
  return count
end

return M
