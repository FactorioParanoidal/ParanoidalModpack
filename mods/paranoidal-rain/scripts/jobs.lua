-- Delayed jobs by tick: storage.jobs[tick] = { {kind = ..., ...}, ... }. Handlers register by kind.
local R = require("scripts.registry")

local M = {}
R.jobs = M

local handlers = {}

function M.handler(kind, fn)
  handlers[kind] = fn
end

function M.after(delay, job)
  local jobs = storage.jobs
  if not jobs then
    jobs = {}
    storage.jobs = jobs
  end
  local tick = game.tick + math.max(1, math.floor(delay))
  local list = jobs[tick]
  if not list then
    list = {}
    jobs[tick] = list
  end
  list[#list + 1] = job
end

function M.run(tick)
  local jobs = storage.jobs
  local list = jobs and jobs[tick]
  if not list then return end
  jobs[tick] = nil
  for i = 1, #list do
    local job = list[i]
    local fn = handlers[job.kind]
    if fn then fn(job) end
  end
end

local EFFECTS = { wash = true, quench = true, chain = true }

-- Keep releases of temporary loads and disabled radars even when weather is off.
-- An overdue quench still owns a cell; abandoning the job would stall that cell forever.
function M.purge(surface_index, cancel_effect)
  local jobs = storage.jobs
  if not jobs then return end
  local now, due = game.tick, nil
  for tick, list in pairs(jobs) do
    local n = 0
    for i = 1, #list do
      local job = list[i]
      local removed = surface_index and job.surface_index == surface_index
      local cancelled = cancel_effect and EFFECTS[job.kind] and cancel_effect(job)
      if not removed and not cancelled then
        if tick >= now then
          n = n + 1
          list[n] = job
        elseif job.kind == "radar-end" or job.kind == "brownout-end" or job.kind == "quench" or job.kind == "wash" then
          due = due or {}
          due[#due + 1] = job
        end
      end
    end
    if n == 0 then jobs[tick] = nil
    else for i = #list, n + 1, -1 do list[i] = nil end end
  end
  if due then for _, job in ipairs(due) do M.after(1, job) end end
end

return M
