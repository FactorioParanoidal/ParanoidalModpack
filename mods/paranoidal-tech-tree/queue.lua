-- Execute a click against the slot that was actually shown. Force queues can
-- change between two players' clicks, before the next deferred GUI refresh.
local G = require('graph')
local Goal = require('goal')
local M = {}

local function same(a, b)
  if #a ~= #b then return false end
  for i,name in ipairs(a) do if b[i] ~= name then return false end end
  return true
end

function M.depends(g, name, prerequisite)
  if not prerequisite then return false end
  local seen, stack = {[name]=true}, {name}
  while #stack > 0 do
    local n = table.remove(stack)
    for _,p in ipairs(g.pre[n] or {}) do
      if p == prerequisite then return true end
      if not seen[p] then seen[p] = true; stack[#stack+1] = p end
    end
  end
  return false
end

function M.add(p, name, quick)
  local force = p.force
  if not Goal.permitted(p, 'start_research') then return 'ptt.permission' end
  local status = G.status(force, name)
  if status ~= 'available' then
    if quick and status == 'locked' then return 'ptt.quick-locked' end
    return 'ptt.status-' .. status
  end
  if #force.research_queue >= Goal.queue_slots then return 'ptt.queue-full' end
  return force.add_research(name) and 'ptt.added' or 'ptt.rejected'
end

function M.remove(p, i, name)
  if not Goal.permitted(p, 'cancel_research') then return 'ptt.permission' end
  local force = p.force
  local list = G.queue(force)
  if not name or list[i] ~= name then return 'ptt.stale' end
  local goal = Goal.get(force)
  local pause = goal and not goal.paused and Goal.needed(force, name)
  table.remove(list, i)
  Goal.rewrite(force, list)
  if not force.valid then return 'ptt.stale' end
  local _, now = G.queue(force)
  if now[name] then return 'ptt.rejected' end
  if goal and Goal.get(force) == goal then
    if goal.ours then
      for n in pairs(goal.ours) do if not now[n] then goal.ours[n] = nil end end
    end
    if pause then Goal.pause(force, name) end
  end
  Goal.fill(force)
end

function M.up(p, i, name, previous)
  if not Goal.permitted(p, 'move_research') then return 'ptt.permission' end
  local force = p.force
  local list = G.queue(force)
  if not name or list[i] ~= name or list[i-1] ~= previous then return 'ptt.stale' end
  if i < 2 then return end
  if M.depends(Goal.graph(force), name, previous) then return 'ptt.queue-move-rejected' end
  local proposed = {}
  for k,n in ipairs(list) do proposed[k] = n end
  proposed[i-1], proposed[i] = name, previous
  Goal.rewrite(force, proposed)
  if not force.valid then return 'ptt.stale' end
  local after = G.queue(force)
  if same(after, proposed) then return end
  -- The setter may silently discard entries. Undo only a plain rejection,
  -- not an intervening completion or a new queue supplied by another script.
  local j = 1
  for _,n in ipairs(proposed) do
    if n == after[j] then j = j+1
    elseif force.technologies[n].researched then return 'ptt.stale' end
  end
  if j > #after and not same(after, list) then Goal.rewrite(force, list) end
  return 'ptt.queue-move-rejected'
end
return M
