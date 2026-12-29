-- Pure deterministic graph model. No GUI, surfaces, mutable prototype data or research writes.
local M = {}

local function visible(t, proto)
  return not (proto or t.prototype).hidden and (t.enabled or t.visible_when_disabled)
end
M.visible = visible

-- The depth of a visible node and the wave of a planned step are both the
-- longest prerequisite chain in an induced subgraph. Keep the same DFS order
-- without exhausting the Lua call stack on long chains introduced by mods.
local function levels(pre, roots, include, back_edge)
  local depth, finished, cycles, active = {}, {}, {}, {}
  local stack, cursor, best = {}, {}, {}
  for _,root in ipairs(roots) do
    if not depth[root] then
      local top = 1
      stack[1], cursor[1], best[1], active[root] = root, 1, 1, true
      while top > 0 do
        local n = stack[top]
        local parent = pre[n] and pre[n][cursor[top]]
        if not parent then
          depth[n], active[n] = best[top], nil
          finished[#finished+1] = n
          top = top - 1
          if top > 0 then best[top] = math.max(best[top], depth[n] + 1) end
        else
          cursor[top] = cursor[top] + 1
          if include[parent] then
            if active[parent] then
              cycles[parent] = true
              best[top] = math.max(best[top], back_edge + 1)
            elseif depth[parent] then best[top] = math.max(best[top], depth[parent] + 1)
            else
              top = top + 1
              stack[top], cursor[top], best[top], active[parent] = parent, 1, 1, true
            end
          end
        end
      end
    end
  end
  return depth, finished, cycles
end

-- is_pack(item): true for real science packs; other research ingredients (module parts, data)
-- only define an era when a technology has no science pack at all.
function M.build(source, is_pack)
  is_pack = is_pack or function() return true end
  local g = { nodes = {}, names = {}, layers = {}, max_depth = 0, cycles = {},
    pre = {}, post = {}, eras = {}, era_of = {}, pack_rank = {}, trigger = {} }
  -- Full prerequisite map, including hidden/disabled technologies: the engine
  -- requires them for research even when the browser does not show them.
  local all, technologies = {}, {}
  for name, technology in pairs(source) do
    all[#all + 1], technologies[name] = name, technology
  end
  table.sort(all)
  for _, name in ipairs(all) do g.post[name] = {} end
  for _, name in ipairs(all) do
    local technology = technologies[name]
    local list = {}
    for pname in pairs(technology.prerequisites) do list[#list + 1] = pname end
    if #list > 1 then table.sort(list) end
    g.pre[name] = list
    local proto = technology.prototype
    if proto.research_trigger then g.trigger[name] = true end
    if visible(technology, proto) then
      g.names[#g.names + 1] = name
      g.nodes[name] = { name = name, parents = {}, children = {} }
    end
  end
  -- Fill both indexes in one walk over sorted technology names. Hidden technologies
  -- still enter the full index; visible children keep the same sorted subsequence.
  for _, name in ipairs(all) do
    local n = g.nodes[name]
    for _, pname in ipairs(g.pre[name]) do
      local post = g.post[pname]
      if post then post[#post + 1] = name end
      if n then
        local parent = g.nodes[pname]
        if parent then
          n.parents[#n.parents + 1] = pname
          parent.children[#parent.children + 1] = name
        end
      end
    end
  end
  local depth, _, cycles = levels(g.pre, g.names, g.nodes, 0)
  g.cycles = cycles
  for _, name in ipairs(g.names) do
    local d = depth[name]
    g.nodes[name].depth = d
    g.max_depth = math.max(d, g.max_depth)
    g.layers[d] = g.layers[d] or {}
    table.insert(g.layers[d], name)
  end
  -- Stable ordering minimizes avoidable shuffling without pretending edges don't cross.
  local rank = {}
  for d = 1, g.max_depth do
    local list = g.layers[d] or {}
    if #list > 1 then
      local scores = {}
      for i, name in ipairs(list) do
        local sum, count = 0, 0
        for _, p in ipairs(g.nodes[name].parents) do sum = sum + (rank[p] or 0); count = count + 1 end
        scores[name] = count > 0 and sum / count or i
      end
      table.sort(list, function(a,b) return scores[a] == scores[b] and a < b or scores[a] < scores[b] end)
    end
    for i,name in ipairs(list) do rank[name] = i; g.nodes[name].rank = i end
  end
  -- Science-pack eras. A pack ranks by the earliest dependency layer that uses it;
  -- a technology belongs to the era of its latest pack. No hand-written pack list.
  local first, ingredients, no_ingredients = {}, {}, {}
  for _, name in ipairs(g.names) do
    local d = g.nodes[name].depth
    local list = technologies[name].research_unit_ingredients or no_ingredients
    ingredients[name] = list
    for _, i in ipairs(list) do
      if not first[i.name] or d < first[i.name] then first[i.name] = d end
    end
  end
  local packs = {}
  for item in pairs(first) do packs[#packs + 1] = item end
  table.sort(packs, function(a, b)
    if first[a] ~= first[b] then return first[a] < first[b] end
    return a < b
  end)
  local science = {}
  for i, item in ipairs(packs) do
    g.pack_rank[item], science[item] = i, is_pack(item)
  end
  local by_key = {}
  g.by_key = by_key
  local function era(key, item, order)
    if not by_key[key] then
      by_key[key] = { key = key, item = item, order = order, layers = {}, depths = {} }
      g.eras[#g.eras + 1] = by_key[key]
    end
    return by_key[key]
  end
  for d = 1, g.max_depth do
    for _, name in ipairs(g.layers[d] or {}) do
      local best, fallback
      for _, i in ipairs(ingredients[name]) do
        if science[i.name] then
          if not best or g.pack_rank[i.name] > g.pack_rank[best] then best = i.name end
        elseif not fallback or g.pack_rank[i.name] > g.pack_rank[fallback] then fallback = i.name end
      end
      best = best or fallback
      local e = best and era(best, best, g.pack_rank[best])
      if not e then
        -- No research cost (trigger technologies): follow the latest era of the prerequisites.
        for _, p in ipairs(g.nodes[name].parents) do
          local pe = by_key[g.era_of[p]]
          if pe and (not e or pe.order > e.order) then e = pe end
        end
        e = e or era("_none", nil, 0)
      end
      g.era_of[name] = e.key
      if not e.layers[d] then e.layers[d] = {}; e.depths[#e.depths + 1] = d end
      table.insert(e.layers[d], name)
    end
  end
  table.sort(g.eras, function(a, b) return a.order < b.order end)
  return g
end

-- Cheap exact check that the visible set still matches the force (scripts may enable/disable technologies).
function M.stale(g, source)
  local count = 0
  for name, t in pairs(source) do
    local shown = visible(t)
    if shown then count = count + 1 end
    if shown ~= (g.nodes[name] ~= nil) then return true end
  end
  return count ~= #g.names
end

-- Presentation only. Start at every direct neighbour, so a link reached again
-- after at least one step has an alternative path. Walk the union just once.
function M.split_links(g, technologies, done, names, direction)
  if #names < 2 or next(g.cycles) then return names, {} end
  local seen, via, stack = {}, {}, {}
  local function visit(name)
    if seen[name] == nil then
      local t = technologies[name]
      seen[name] = not done[name] and not g.trigger[name] and g.nodes[name] ~= nil
        and t ~= nil and t.enabled
      if seen[name] then stack[#stack + 1] = name end
    end
    return seen[name]
  end
  for _, name in ipairs(names) do visit(name) end
  if #stack < 2 then return names, {} end
  while #stack > 0 do
    local node = g.nodes[table.remove(stack)]
    for _, name in ipairs(node[direction]) do
      if visit(name) then via[name] = true end
    end
  end
  local direct, folded = {}, {}
  for _, name in ipairs(names) do
    local list = via[name] and folded or direct
    list[#list + 1] = name
  end
  return direct, folded
end

function M.chain(g, selected)
  local seen = {}
  if not selected then return seen end
  local stack = {selected}
  seen[selected] = true
  while #stack > 0 do
    local n = table.remove(stack)
    -- Hidden prerequisites can be inspected from the right panel. They have
    -- no own card, but their visible neighbours should still be navigable.
    for _,p in ipairs(g.pre[n] or {}) do
      if g.nodes[p] and not seen[p] then seen[p] = true; stack[#stack+1] = p end
    end
  end
  for _,c in ipairs(g.post[selected] or {}) do if g.nodes[c] then seen[c] = true end end
  return seen
end

-- Optionally capture visibility in this same pass, not once per card or tick.
function M.snapshot(force, g)
  local done, disabled, stale, count = {}, g and {}, false, 0
  for name, t in pairs(force.technologies) do
    if t.researched then done[name] = true end
    if g then
      local enabled = t.enabled
      if not enabled then disabled[name] = true end
      local shown = not t.prototype.hidden and (enabled or t.visible_when_disabled)
      if shown then count = count + 1 end
      if shown ~= (g.nodes[name] ~= nil) then stale = true end
    end
  end
  return done, disabled, g and (stale or count ~= #g.names)
end

function M.same_members(a, b)
  if a == b then return true end
  if not (a and b) or table_size(a) ~= table_size(b) then return false end
  for name in pairs(a) do if not b[name] then return false end end
  return true
end

function M.queue(force)
  local list, index = {}, {}
  for i, t in ipairs(force.research_queue or {}) do
    local name = t.name
    list[i], index[name] = name, index[name] or i
  end
  return list, index
end

-- Number of unresearched technologies needed for `name`, including itself.
function M.remaining(g, done, name, mark)
  if done[name] then return 0 end
  mark.stamp = (mark.stamp or 0) + 1
  local stamp, seen, count = mark.stamp, mark.seen, 0
  local stack = mark.stack
  stack[1] = name
  seen[name] = stamp
  while #stack > 0 do
    local n = table.remove(stack)
    count = count + 1
    for _, p in ipairs(g.pre[n] or {}) do
      if not done[p] and seen[p] ~= stamp then seen[p] = stamp; stack[#stack + 1] = p end
    end
  end
  return count
end

function M.marker() return { seen = {}, stack = {}, stamp = 0 } end

-- The path highlight and cancellation policy need membership, not scores,
-- sorted waves, unit costs or access to the entire force technology table.
function M.closure(g, target, done, order)
  local set = {}
  if not target or done[target] or not g.pre[target] then return set end
  local stack = { target }
  set[target] = true
  while #stack > 0 do
    local n = table.remove(stack)
    if order then order[#order+1] = n end
    for _, p in ipairs(g.pre[n] or {}) do
      if not done[p] and not set[p] then set[p] = true; stack[#stack + 1] = p end
    end
  end
  return set
end

-- Wave 1 = everything whose prerequisites are researched now. Queue filling
-- needs the same priority order but not the cost or presentation lists.
function M.plan(g, force, target, done, queue_only, estimate)
  local techs = force.technologies
  if not techs[target] or done[target] then return nil end
  local order = {}
  local set = M.closure(g, target, done, order)
  local wave, finished, cycles = levels(g.pre, order, set, 1)
  local cyclic = next(cycles) ~= nil
  local plan = { target = target, set = set, count = #order, waves = {}, ready = {},
    triggers = {}, blocked = {}, cost = {}, units = {}, score = {}, wave = wave, order = {} }
  local cost = {}
  for _, n in ipairs(order) do
    local k = wave[n]
    if not queue_only then
      plan.waves[k] = plan.waves[k] or {}
      table.insert(plan.waves[k], n)
      plan.max_wave = math.max(plan.max_wave or 0, k)
    end
    local t = techs[n]
    if not t or not t.enabled then plan.blocked[#plan.blocked + 1] = n
    elseif g.trigger[n] then
      if k == 1 then plan.triggers[#plan.triggers + 1] = n end
    else
      plan.order[#plan.order + 1] = n
      if not queue_only then
        local units, partial
        if estimate then units, partial = estimate(t) else units = t.research_unit_count end
        plan.units[n] = units
        if partial then plan.partial_cost = true end
        for _, i in ipairs(t.research_unit_ingredients or {}) do
          cost[i.name] = (cost[i.name] or 0) + i.amount * units
        end
      end
    end
  end
  -- Score: how many path technologies depend on this one (transitively).
  local seen, stack = {}, {}
  for i = #finished, 1, -1 do
    local n, only, branch = finished[i], nil, cyclic
    if not branch then
      for _, child in ipairs(g.post[n] or {}) do
        if set[child] then
          if only and only ~= child then branch = true; break end
          only = child
        end
      end
    end
    if not branch then
      plan.score[n] = only and (1 + plan.score[only]) or 0
    else
      -- Distinct children can reach the same descendant; never sum their scores.
      local count = 0
      seen[n], stack[1] = i, n
      while #stack > 0 do
        local c = table.remove(stack)
        for _, child in ipairs(g.post[c] or {}) do
          if set[child] and seen[child] ~= i then seen[child] = i; count = count + 1; stack[#stack+1] = child end
        end
      end
      plan.score[n] = count
    end
  end
  local function better(a, b)
    if wave[a] ~= wave[b] then return wave[a] < wave[b] end
    if plan.score[a] ~= plan.score[b] then return plan.score[a] > plan.score[b] end
    return a < b
  end
  table.sort(plan.order, better)
  if queue_only then return plan end
  for _, list in pairs(plan.waves) do table.sort(list, better) end
  -- Eligible technologies were collected during costing. Wave 1 is the sorted prefix.
  for _, n in ipairs(plan.order) do
    if wave[n] ~= 1 then break end
    plan.ready[#plan.ready + 1] = n
  end
  for item, amount in pairs(cost) do plan.cost[#plan.cost + 1] = { name = item, amount = amount } end
  table.sort(plan.cost, function(a, b)
    local ra, rb = g.pack_rank[a.name] or 999, g.pack_rank[b.name] or 999
    if ra ~= rb then return ra < rb end
    return a.name < b.name
  end)
  table.sort(plan.blocked); table.sort(plan.triggers)
  return plan
end

-- ctx (optional) = { g = graph, done = snapshot }: avoids per-call API tables on large refreshes.
function M.status(force, name, queue_index, ctx)
  local t
  if ctx and ctx.disabled then
    if ctx.done[name] then return 'done' end
    if not ctx.g.pre[name] or ctx.disabled[name] or not ctx.active then return 'disabled' end
  else
    t = force.technologies[name]
    if not t then return 'disabled' end
    if ctx and ctx.done[name] or not ctx and t.researched then return 'done' end
    if not t.enabled or not force.research_enabled then return 'disabled' end
  end
  local i = queue_index and queue_index[name]
  if not queue_index then
    for k, q in ipairs(force.research_queue or {}) do if q.name == name then i = k; break end end
  end
  if i then return i == 1 and "current" or "queued" end
  if ctx then
    for _, p in ipairs(ctx.g.pre[name] or {}) do if not ctx.done[p] then return "locked" end end
    if ctx.g.trigger[name] then return "trigger" end
  else
    for _, p in pairs(t.prerequisites) do if not p.researched then return "locked" end end
    if t.prototype.research_trigger then return "trigger" end
  end
  return "available"
end

-- Lua string.lower is ASCII-only. Explicit Russian case folding for localised search.
function M.lower(s)
  s = string.lower(s)
  -- Both Russian uppercase patterns start with D0. Keep the final gsub's second result.
  if not s:find("\208", 1, true) then return s, 0 end
  s = s:gsub("\208([\144-\175])", function(b)
    local v = b:byte()
    return v < 160 and ("\208" .. string.char(v + 32)) or ("\209" .. string.char(v - 32))
  end)
  return s:gsub("Ё", "ё")
end
return M
