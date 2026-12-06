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

function M.take_explosion_budget()
  local tick = game.tick
  if budget_tick ~= tick then budget_tick, budget_used = tick, 0 end
  if budget_used >= C.MAX_EXPLOSIONS_PER_TICK then return false end
  budget_used = budget_used + 1
  return true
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
  local kind = bucket[i].kind == "explode" and "blast" or "normal"
  local lane = bucket[kind]
  if not lane then lane = {}; bucket[kind] = lane end
  lane[#lane + 1] = i
end

local function index_bucket(bucket)
  for i = 1, #bucket do index_task(bucket, i) end
end

function M.schedule(delay, task)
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

local function idle_cleanup()
  storage.sched = nil
  storage.checked = nil
  storage.checked_n = nil
end

-- Each FIFO holds flat segments, one per original due tick. Within a segment the
-- original bucket index breaks ties, even when both classes arrive interleaved.
local function push(ready, kind, bucket, positions, due)
  if not positions then return end
  local q = ready[kind]
  if not q then q = { head = 1, tail = 0 }; ready[kind] = q end
  q.tail = q.tail + 1
  q[q.tail] = { due = due, tasks = bucket, positions = positions, at = 1, last = #positions }
end

local function run_task(task)
  local handler = handlers[task.kind]
  if handler then handler(task) end
end

local function take(ready, kind, segment)
  local at = segment.at
  local i = segment.positions[at]
  local task = segment.tasks[i]
  segment.tasks[i], segment.positions[at] = nil, nil
  if at < segment.last then
    segment.at = at + 1
  else
    local q = ready[kind]
    q[q.head] = nil
    q.head = q.head + 1
    if q.head > q.tail then ready[kind] = nil end
  end
  run_task(task)
end

local function run_due(bucket, tick)
  local ready = storage.flo_ready
  if bucket and not ready and #bucket <= C.MAX_TASKS_PER_TICK then
    -- Keep the common case as one dense-array pass, with no scheduler tables to allocate.
    local blocked
    for i = 1, #bucket do
      local task = bucket[i]
      if task.kind ~= "explode" or M.take_explosion_budget() then
        bucket[i] = nil
        run_task(task)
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
  local blasts_allowed = true
  for _ = 1, C.MAX_TASKS_PER_TICK do
    local normal = ready.normal and ready.normal[ready.normal.head]
    local blast = blasts_allowed and ready.blast and ready.blast[ready.blast.head]
    if blast and (not normal or blast.due < normal.due or (blast.due == normal.due and
        blast.positions[blast.at] < normal.positions[normal.at])) then
      blasts_allowed = M.take_explosion_budget() -- ordinary handlers can spend it too
      if blasts_allowed then take(ready, "blast", blast)
      elseif normal then take(ready, "normal", normal) else break end
    elseif normal then take(ready, "normal", normal)
    else break end
  end
  storage.flo_ready = (ready.normal or ready.blast) and ready or nil
end

on_tick = function(event)
  local sched = storage.sched
  local tick = event.tick
  if sched then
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
      for _, t in ipairs(stale) do
        local old = sched[t]
        sched[t] = nil
        for _, task in ipairs(old) do M.schedule(1, task) end
      end
    end

    if not M.pending() then idle_cleanup() end
  else
    idle_cleanup()
  end
  M.sync()
end

return M
