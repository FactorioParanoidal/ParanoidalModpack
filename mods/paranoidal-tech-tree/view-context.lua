-- One snapshot for the tree, queue and panel during a synchronous UI action.
-- No GUI objects, callbacks or LuaCustomTable handles enter the saved snapshot.
local G = require('graph')
local Goal = require('goal')
local M = {}

function M.new(p, s)
  local force = p.force
  local g = Goal.graph(force)
  local done, disabled, stale = G.snapshot(force, g)
  if stale then g = Goal.graph(force, true) end
  local queue, qi = G.queue(force)
  local cache = s.rcache
  if not (cache and cache.graph_serial == g.serial and G.same_members(cache.done, done)) then
    cache = {graph_serial=g.serial, done=done, map={}}
    s.rcache = cache
  else done = cache.done end
  return {g=g, done=done, disabled=disabled, active=force.research_enabled, queue=queue, qi=qi,
    goal=Goal.get(force), mark=G.marker(), rcache=cache.map}
end

function M.remaining(ctx, name)
  local value = ctx.rcache[name]
  if value == nil then
    value = G.remaining(ctx.g, ctx.done, name, ctx.mark)
    ctx.rcache[name] = value
  end
  return value
end

function M.highlight(ctx, s, name)
  local target = s.pinned or s.selected
  if not target then return false end
  if ctx.target ~= target then
    ctx.path = G.closure(ctx.g, target, ctx.done)
    ctx.target = target
  end
  return ctx.path[name]
end

function M.record(s, ctx)
  s.tree_inputs = {done=ctx.done, disabled=ctx.disabled, active=ctx.active, qi=ctx.qi}
end

-- A queue reorder changes the numbers, not membership of the queued filter.
function M.membership_changed(s, ctx, status, show_disabled)
  local old = s.tree_inputs
  if not old or s.tree_serial ~= ctx.g.serial then return true end
  if status and status ~= 'all' then
    return old.done ~= ctx.done or old.active ~= ctx.active or not G.same_members(old.disabled, ctx.disabled)
      or not G.same_members(old.qi, ctx.qi)
  end
  if not show_disabled then
    return old.active ~= ctx.active or not G.same_members(old.disabled, ctx.disabled) or old.done ~= ctx.done
  end
  return false
end

-- Only eras whose membership, disclosure controls or implicit expansion changed
-- need a new subtree. Explicitly opened/closed eras keep the user's decision.
function M.era_changed(s, key, names, ctx, actionable)
  if s.searching or s.filtered then return false end
  local old = s.tree_inputs
  local auto = s.expanded[key] == nil and not s.chain
  if old.done == ctx.done and not auto then return false end
  local open = false
  for _,n in ipairs(names) do
    if old.done[n] ~= ctx.done[n] then return true end
    if auto and not open and ctx.active and not ctx.disabled[n] and not ctx.done[n] then
      open = actionable(n)
    end
  end
  return auto and open ~= s.open_now[key]
end
return M
