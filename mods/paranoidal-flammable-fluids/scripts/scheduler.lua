-- Delayed tasks: storage.sched[tick] = { {kind = ..., ...}, ... }.
-- on_tick is registered only while tasks are pending. Every task kind has a handler; tasks over
-- the per-tick budget move to the next tick, so a huge fire never runs in one tick.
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

function M.sync()
  local sched = storage.sched
  local want = sched ~= nil and next(sched) ~= nil
  if want == ticking then return end
  ticking = want
  script.on_event(defines.events.on_tick, want and on_tick or nil)
end

function M.schedule(delay, task)
  local sched = storage.sched
  if not sched then
    sched = {}
    storage.sched = sched
  end
  local was_empty = next(sched) == nil
  local tick = game.tick + math.max(1, math.floor(delay))
  local bucket = sched[tick]
  if not bucket then
    bucket = {}
    sched[tick] = bucket
  end
  bucket[#bucket + 1] = task
  if was_empty then M.sync() end
end

function M.pending()
  return storage.sched ~= nil and next(storage.sched) ~= nil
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

on_tick = function(event)
  local sched = storage.sched
  local tick = event.tick
  if sched then
    bind_legacy(sched)
    local bucket = sched[tick]
    if bucket then
      sched[tick] = nil
      local done, deferred = 0, nil
      for i = 1, #bucket do
        local task = bucket[i]
        if done < C.MAX_TASKS_PER_TICK and (task.kind ~= "explode" or M.take_explosion_budget()) then
          done = done + 1
          local handler = handlers[task.kind]
          if handler then handler(task) end
        else
          deferred = deferred or {}
          deferred[#deferred + 1] = task
        end
      end
      if deferred then
        local nxt = sched[tick + 1]
        if nxt then
          for _, task in ipairs(nxt) do deferred[#deferred + 1] = task end
        end
        sched[tick + 1] = deferred
      end
    end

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

    if next(sched) == nil then idle_cleanup() end
  else
    idle_cleanup()
  end
  M.sync()
end

return M
