-- Delayed tasks: storage.sched[tick] = { {kind = ..., ...}, ... }.
-- Small due buckets run directly. During a backlog, retain cursors instead of copying the
-- unserved tail every tick. Two FIFO lanes let ordinary tasks pass quota-blocked explosions.
local FO = require("scripts.registry")
local C = require("scripts.config")

local M = {}
FO.sched = M

local handlers = {}

function M.register(kind, handler)
  handlers[kind] = handler
end

-- Explosion budget, shared by queued and immediate explosions. Deterministic: every peer
-- runs the same events in the same order within a tick.
local budget_tick, budget_used = -1, 0

local function explosion_available(tick)
  return (budget_tick == tick and budget_used or 0) < C.MAX_EXPLOSIONS_PER_TICK
end

local function reserve_explosion(tick)
  if budget_tick ~= tick then budget_tick, budget_used = tick, 0 end
  if budget_used >= C.MAX_EXPLOSIONS_PER_TICK then return false end
  budget_used = budget_used + 1
  return true
end

function M.take_explosion_budget()
  return reserve_explosion(game.tick)
end

-- Cancelled ignitions cost no dispatch slot, but retiring a large backlog is still bounded.
local CANCELS_PER_TICK = C.MAX_TASKS_PER_TICK

-- Coordinate-only effects can outlive a surface.clear(), which keeps the LuaSurface valid.
local function effect_surface(task)
  if task.kind == "explode" then return task.rec.surface end
  if task.kind == "hot-spill" then return task.surface end
end

local function epoch(surface)
  return (storage.flo_clear_epochs and storage.flo_clear_epochs[surface.index]) or 0
end

function M.on_surface_cleared(event)
  local epochs = storage.flo_clear_epochs or {}
  storage.flo_clear_epochs = epochs
  local index = event.surface_index
  epochs[index] = (epochs[index] or 0) + 1
  FO.traps.forget_surface(index)
end

local function cancelled(task, can_discard)
  local kind = task.kind
  local surface = effect_surface(task)
  if surface then
    if not surface.valid or (task.epoch or 0) ~= epoch(surface) then return true end
    -- Protection may have started while a blast waited for a slot. Thermal
    -- pulses still deal heat damage; their handler suppresses only the fire.
    return kind == "explode" and FO.protection.covers(surface, task.rec.position)
  end
  if kind == "fuse" or kind == "trap" then return not (task.entity and task.entity.valid) end
  if kind ~= "tank" and kind ~= "cook" then return false end
  local key = kind == "tank" and "tanks" or "cook"
  local owners = storage[key]
  local owner = owners and owners[task.id]
  if not (owner and task.ignition and task.ignition == owner.ignition) then return true end
  if owner.entity.valid then return false end
  -- A mined store needs no live dispatch. Never retire its replacement's token.
  if can_discard then
    owners[task.id] = nil
    if not next(owners) then storage[key] = nil end
  end
  return true
end

local function requires_explosion_slot(task)
  return task.kind == "explode" or (task.kind == "tank" and task.overheated)
end

local on_tick
local ticking = false -- registration state of on_tick in this Lua state (set again in on_load)

function M.pending()
  return storage.flo_ready ~= nil or (storage.sched ~= nil and next(storage.sched) ~= nil)
end

function M.sync()
  local want = M.pending()
  if want == ticking then return end
  ticking = want
  script.on_event(defines.events.on_tick, want and on_tick or nil)
end

-- Index original positions, not copies of tasks (some handlers reschedule the same table).
local function index_task(bucket, i)
  local kind = requires_explosion_slot(bucket[i]) and "blast" or "normal"
  local lane = bucket[kind]
  if not lane then lane = {}; bucket[kind] = lane end
  lane[#lane + 1] = i
end

local function index_bucket(bucket)
  for i = 1, #bucket do index_task(bucket, i) end
end

function M.schedule(delay, task)
  local surface = effect_surface(task)
  if surface and surface.valid and not task.epoch then task.epoch = epoch(surface) end
  local sched = storage.sched
  if not sched then
    sched = {}
    storage.sched = sched
  end
  local tick = game.tick + math.max(1, math.floor(delay))
  local bucket = sched[tick]
  if not bucket then
    bucket = {}
    sched[tick] = bucket
  end
  local i = #bucket + 1
  bucket[i] = task
  if bucket.normal or bucket.blast then
    index_task(bucket, i)
  elseif i > C.MAX_TASKS_PER_TICK then
    index_bucket(bucket) -- normally just limit + 1 entries; older saves can have larger buckets
  end
  if not ticking then M.sync() end
end

function M.next_ignition()
  local n = (storage.flo_next_ignition or 0) + 1
  storage.flo_next_ignition = n
  return n
end

-- Adopt saved, unversioned schedules on the first allowed tick, never in on_load.
-- A live legacy ignition with a single task keeps its due time. For ambiguous legacy duplicates,
-- keep at most one chain and do not let an earlier possible orphan debit the new record.
local function bind_legacy(sched)
  if storage.flo_ignitions_bound then return end
  local seen = storage.fuse_seen or {}
  local pending = { tank = {}, cook = {} }
  local runs = { tank = storage.tanks, cook = storage.cook }
  for due, bucket in pairs(sched) do
    for _, task in ipairs(bucket) do
      local kind = task.kind
      if kind == "fuse" and not task.run then
        task.run = seen
      elseif pending[kind] and not task.ignition then
        local run = runs[kind] and runs[kind][task.id]
        if run and not run.ignition then
          local match = pending[kind][task.id]
          if not match or due > match.due then pending[kind][task.id] = { due = due, task = task } end
        end
      end
    end
  end
  for _, kind in ipairs({ "tank", "cook" }) do
    for id, match in pairs(pending[kind]) do
      local ignition = M.next_ignition()
      runs[kind][id].ignition = ignition
      match.task.ignition = ignition
    end
  end
  storage.fuse_seen = nil
  storage.flo_ignitions_bound = true
end

-- A cooldown belongs to the damaged store, not to the last unrelated scheduled task.
-- Expired checks are reclaimed by core.check_cooldown without keeping on_tick active.

-- Each FIFO holds flat segments, one per original due tick. Within a segment the
-- original bucket index breaks ties, even when both classes arrive interleaved.
local function push(ready, kind, bucket, positions, due)
  if not positions then return end
  local q = ready[kind]
  if not q then q = { head = 1, tail = 0 }; ready[kind] = q end
  q.tail = q.tail + 1
  q[q.tail] = { due = due, tasks = bucket, positions = positions, at = 1, last = #positions }
end

local function run_task(task, tick)
  -- Delayed tank completions revalidate fuel/protection before taking their own slot.
  if task.kind == "explode" then reserve_explosion(tick) end
  local handler = handlers[task.kind]
  if handler then handler(task) end
end

local function discard_head(ready, kind, segment, i)
  local at = segment.at
  segment.tasks[i], segment.positions[at] = nil, nil
  if at < segment.last then
    segment.at = at + 1
  else
    local q = ready[kind]
    q[q.head] = nil
    q.head = q.head + 1
    if q.head > q.tail then ready[kind] = nil end
  end
end

local function run_due(bucket, tick)
  local ready = storage.flo_ready
  if bucket and not ready and #bucket <= C.MAX_TASKS_PER_TICK then
    -- Keep the common case as one dense-array pass, with no scheduler tables to allocate.
    local blocked
    for i = 1, #bucket do
      local task = bucket[i]
      if cancelled(task, true) then
        bucket[i] = nil
      elseif not requires_explosion_slot(task) or explosion_available(tick) then
        bucket[i] = nil
        run_task(task, tick)
      else
        blocked = blocked or {}
        blocked[#blocked + 1] = i
      end
    end
    if blocked then
      ready = {}; push(ready, "blast", bucket, blocked, tick); storage.flo_ready = ready
    end
    return
  end
  if not ready and not bucket then return end
  ready = ready or {}
  if bucket then
    if not (bucket.normal or bucket.blast) then index_bucket(bucket) end
    push(ready, "normal", bucket, bucket.normal, tick)
    push(ready, "blast", bucket, bucket.blast, tick)
  end
  local work_left, cancels_left = C.MAX_TASKS_PER_TICK, CANCELS_PER_TICK
  local normal_open, blast_open = true, true
  while work_left > 0 do
    local normal = normal_open and ready.normal and ready.normal[ready.normal.head]
    local blast = blast_open and ready.blast and ready.blast[ready.blast.head]
    local kind, segment
    if blast and (not normal or blast.due < normal.due or (blast.due == normal.due and
        blast.positions[blast.at] < normal.positions[normal.at])) then
      kind, segment = "blast", blast
    elseif normal then
      kind, segment = "normal", normal
    else
      break
    end
    local i = segment.positions[segment.at]
    local task = segment.tasks[i]
    if cancelled(task, cancels_left > 0) then
      if cancels_left > 0 then
        discard_head(ready, kind, segment, i)
        cancels_left = cancels_left - 1
      elseif kind == "normal" then normal_open = false
      else blast_open = false end
    elseif kind == "blast" and not explosion_available(tick) then
      blast_open = false -- leave the first live blast in place; ordinary tasks can pass it
    else
      discard_head(ready, kind, segment, i)
      work_left = work_left - 1
      run_task(task, tick)
    end
  end
  storage.flo_ready = (ready.normal or ready.blast) and ready or nil
end

on_tick = function(event)
  local sched = storage.sched
  local tick = event.tick
  if sched or storage.flo_ready then
    sched = sched or {}
    bind_legacy(sched)
    local bucket = sched[tick]
    sched[tick] = nil
    run_due(bucket, tick)

    -- Safety net: a bucket in the past (e.g. edited save) would block the handler forever.
    if tick % 600 == 0 then
      local stale = {}
      for t in pairs(sched) do
        if t <= tick then stale[#stale + 1] = t end
      end
      table.sort(stale)
      for _, t in ipairs(stale) do
        local old = sched[t]
        sched[t] = nil
        for _, task in ipairs(old) do M.schedule(1, task) end
      end
    end

  end
  if not M.pending() then storage.sched = nil end
  M.sync()
end

return M
