-- The Inferno Oilfield: one graph drives the cold survey, the live fire and
-- the depot gauges. The tanks are scenario machinery, never filled with real
-- fuel. An unsuccessful shift resets its valves, not the surface or inventory.
local K = require("legendary.kit")
local H = {}
local function msg(key, ...) return { "pd-oil." .. key, ... } end
local function pos(x, y) return { x = x + 0.5, y = y + 0.5 } end
local HOT, COLD, GAS = { 1, 0.19, 0.08 }, { 0.39, 0.89, 1 }, { 1, 0.81, 0.27 }
local SAFE, DIM = { 0.45, 1, 0.58 }, { 0.58, 0.56, 0.52 }
local N, SOURCE, SINK, LIMIT = 5, 1, 25, 5
local function id(a, b) return a + N*b + 1 end
local function coords(i) return -40 + 20*((i-1)%N), -26 + 16*math.floor((i-1)/N) end
local function node(i) return pos(coords(i)) end
local function tank(i) return pos(-40+16*i, 53) end
local function blocked(d, index) return d.phase == "plan" and d.marks[index] or d.closed[index] end

function H.brief() return msg("brief") end

-- A buried crossing in every span lets the engineer cut across the network.
-- No valve is trapped on the wrong side of an unbroken wall of pipes.
local function span(plan, x, y, horizontal, length, gas, key)
  local mid = length / 2
  local pipe = gas and prototypes.entity["bob-steel-pipe"] and "bob-steel-pipe" or "pipe"
  for n = 1, length - 1 do
    local diff = n-mid
    if math.abs(diff) >= 3 then
      local name, dir = pipe, nil
      if math.abs(diff) == 3 then
        name = "pipe-to-ground"
        dir = horizontal and (diff < 0 and "west" or "east") or (diff < 0 and "north" or "south")
      end
      plan:put(name, x + (horizontal and n or 0), y + (horizontal and 0 or n),
        { force = "legend", invincible = true, locked = true, sealed = true, fixed = true, dir = dir })
    end
  end
  if key then
    local vx, vy = x + (horizontal and mid or 2), y + (horizontal and 2 or mid)
    plan:fill("hazard-concrete-left", vx-1, vy-1, vx+1, vy+1)
    local lever = plan:lever(key, vx, vy)
    if lever then return { x = lever.x, y = lever.y } end
  end
end

function H.layout(plan, site)
  local d, rng = site.data, plan.rng
  plan:fill("dirt-5", -64, -64, 63, 63)
  plan:wall_ring(-62, -62, 61, 61, { { -1,-62 }, { 0,-62 }, { 1,-62 } })
  plan:fill("refined-concrete", -42, -55, 39, -35)
  plan:fill("concrete", -35, 44, 35, 59)
  d.edges, d.links = {}, {}
  for i = 1, SINK do d.links[i] = {} end
  local function connect(a, b, horizontal)
    local u = id(a,b)
    local v = horizontal and u+1 or u+N
    local cross = not horizontal and b == 2
    -- Keep all columns and the outer loop. Losing a random inner crosslink
    -- changes the possible shortcuts, but cannot bypass the five-valve cut.
    if horizontal and b > 0 and b < N-1 and rng.chance(0.35) then return end
    local gas = (horizontal or b > 2) and v ~= SINK and rng.chance(0.42)
    local valve = cross or (u ~= SOURCE and v ~= SINK and rng.chance(0.52))
    local index = #d.edges+1
    local x,y = coords(u)
    local at = span(plan, x, y, horizontal, horizontal and 20 or 16, gas, valve and ("valve-" .. index))
    d.edges[index] = { u = u, v = v, gas = gas, horizontal = horizontal, at = at }
    for _, i in ipairs({ u, v }) do d.links[i][#d.links[i]+1] = index end
  end
  for b = 0, N-1 do
    for a = 0, N-1 do
      local x,y = coords(id(a,b))
      plan:put("pipe", x, y, { force = "legend", locked = true, sealed = true, invincible = true })
      if a < N-1 then connect(a, b, true) end
      if b < N-1 then connect(a, b, false) end
    end
  end
  span(plan, -34, -49, true, 20, false, "sample-1")
  span(plan, -34, -41, true, 20, true, "sample-2")
  plan:lever("ignite", 0, -42)
  plan:lever("flare", 25, -44)
  plan:put("pumpjack", -46, -30, { force = "legend", invincible = true, locked = true, sealed = true })
  for i = 1, 4 do
    local at = tank(i)
    plan:put("storage-tank", at.x-1.5, at.y-1.5, { force = "legend", key = "tank-" .. i,
      invincible = true, locked = true, sealed = true, required = true })
  end
  d.phase, d.samples, d.closed, d.marks, d.burning = "plan", {}, {}, {}, {}
  d.used, d.cut, d.tanks = 0, 0, {}
end

-- Flood without crossing the depot. Each incoming link is counted once, even
-- in a cyclic network. mode 'gas' closes a front under zero-time edges only.
local function flood(d, seeds, gas_only)
  local seen, queue, head, approaches = {}, {}, 1, 0
  for u in pairs(seeds) do seen[u] = true; queue[#queue+1] = u end
  while head <= #queue do
    local u = queue[head]
    head = head+1
    for _, index in ipairs(d.links[u]) do
      local e = d.edges[index]
      if not blocked(d, index) and (not gas_only or e.gas) then
        local v = u == e.u and e.v or e.u
        if v == SINK then approaches = approaches+1
        elseif not seen[v] then seen[v] = u; queue[#queue+1] = v end
      end
    end
  end
  return seen, approaches
end

local function mark(site, a, b, colour, gas, ttl)
  local function stroke(p, q)
    return K.keep(site, K.line(site, p, q, colour, ttl, gas and 4 or 3, gas and 0.45 or 1.2), not ttl)
  end
  if not gas then return { stroke(a, b) } end
  local x,y = a.y == b.y and 0 or 0.3, a.y == b.y and 0.3 or 0
  return { stroke({a.x+x,a.y+y}, {b.x+x,b.y+y}), stroke({a.x-x,a.y-y}, {b.x-x,b.y-y}) }
end

local function signal(site, i)
  local d = site.data
  local at = tank(i)
  local state = d.tanks[i] or "ready"
  local colour = state == "saved" and SAFE or state == "ready" and COLD or HOT
  local label = d.indicators[i]
  if label.valid then label.color, label.text = colour, msg(state, i) end
  if d.branches[i].valid then d.branches[i].color = colour end
  K.circle(site, at, 2.8, colour, 90, false)
end

local function gauges(site)
  local d = site.data
  local origin = next(d.burning) and d.burning or { [SOURCE] = true }
  local reachable, count = flood(d, origin, false)
  d.approaches = count
  if d.gauge.valid then d.gauge.text = msg("inlets", count) end
  for i, e in ipairs(d.edges) do
    local off = blocked(d, i)
    local burning = d.burning[e.u] and d.burning[e.v]
    local tint = off and SAFE or burning and HOT or not reachable[e.u] and DIM or e.gas and GAS or COLD
    for _, line in ipairs(e.lines) do if line.valid then line.color = tint end end
    if e.label and e.label.valid then
      e.label.text, e.label.color = off and "X" or d.marks[i] and "[!]" or "+", tint
    end
  end
end

local function gas_mark(horizontal) return horizontal and "← →" or "↑↓" end

function H.built(site)
  local d = site.data
  d.gas_marked = true
  for _, e in ipairs(d.edges) do
    e.lines = mark(site, node(e.u), node(e.v), e.gas and GAS or COLD, e.gas)
    if e.at then e.label = K.text(site, { e.at.x, e.at.y-1.9 }, "+", COLD, 1.5, nil, true) end
    if e.gas then
      local a, b = node(e.u), node(e.v)
      K.ground_text(site, { (a.x+b.x)/2, (a.y+b.y)/2 }, gas_mark(e.horizontal), GAS, 1, true)
    end
  end
  K.text(site, pos(0,-57), msg("entry"), COLD, 1.2, nil, true)
  K.text(site, pos(-24,-53), msg("rig"), COLD, 1, nil, true)
  d.indicators, d.branches, d.demo = {}, {}, {}
  for i = 1, 2 do
    local y = i == 1 and -49 or -41
    mark(site, pos(-34,y), pos(-14,y), i == 1 and COLD or GAS, i == 2)
    d.demo[i] = K.text(site, pos(-24,y-1), msg(i == 1 and "liquid" or "gas"), i == 1 and COLD or GAS, 1, nil, true)
  end
  K.keep(site, K.line(site, pos(-34,-49), pos(-34,-41), COLD, nil, 4), true)
  K.keep(site, K.line(site, pos(-14,-49), pos(-14,-41), COLD, nil, 4), true)
  K.text(site, pos(0,-45), msg("ignite"), HOT, 1.4, nil, true)
  K.circle(site, pos(0,-42), 1.8, { 1, 0.1, 0.05, 0.45 }, nil, true, true)
  d.flare_label = K.text(site, pos(25,-47), msg("bypass"), GAS, 1.05, nil, true)
  K.text(site, pos(-40,-29), msg("source"), HOT, 1.25, nil, true)
  d.gauge = K.text(site, pos(40,41), "", COLD, 1.2, nil, true)
  K.keep(site, K.line(site, node(SINK), pos(40,45), GAS, nil, 5), true)
  K.keep(site, K.line(site, pos(40,45), pos(-24,45), GAS, nil, 5), true)
  for i = 1, 4 do
    local p = tank(i)
    d.indicators[i] = K.text(site, { p.x, p.y-3.5 }, msg("ready", i), COLD, 1.2, nil, true)
    d.branches[i] = K.keep(site, K.line(site, p, { p.x, 45.5 }, COLD, nil, 4), true)
  end
  d.bridge = K.keep(site, K.line(site, tank(1), tank(2), GAS, nil, 4, 0.5), true)
  gauges(site)
end

local function burn(site, u, from)
  local d = site.data
  local p = node(u)
  d.burning[u] = from or true
  K.explode(site, p, 3.2, 55, "big-explosion")
  K.circle(site, p, 2.2, { 1, 0.18, 0.05, 0.38 }, K.ticks(12), true)
  if from then K.line(site, node(from), p, HOT, 140, 8) end
end

local function emergency(site, now)
  local d = site.data
  d.phase, d.next, d.slot, d.cut = "relief", now+K.ticks(6), 1, 2
  if d.flare then d.tanks[1] = "saved"; signal(site, 1) end
  K.say(site, msg(d.flare and "flaring" or "emergency"))
end

-- Advance through ONE liquid span, then through every connected open gas
-- span in the same pulse. Newly reached liquid nodes cannot leapfrog a row.
local function advance(site, now, gas_only)
  local d, reached = site.data, {}
  if not gas_only then
    for u in pairs(d.burning) do
      for _, index in ipairs(d.links[u]) do
        local e = d.edges[index]
        local v = u == e.u and e.v or e.u
        if not blocked(d, index) and not d.burning[v] and not reached[v] then reached[v] = u end
      end
    end
    for v, from in pairs(reached) do burn(site, v, from) end
  end
  local gas = flood(d, d.burning, true)
  for v, from in pairs(gas) do if not d.burning[v] then burn(site, v, from) end end
  gauges(site)
  if d.burning[SINK] then emergency(site, now) end
end

local function launch(site)
  local d = site.data
  d.phase, d.used, d.burning, d.closed = "fire", 0, {}, {}
  d.next = K.now(site) + K.ticks(12)
  burn(site, SOURCE)
  advance(site, K.now(site), true)
  K.say(site, msg("launched", K.ticks(12)/60))
end

local function pulse(site)
  local d, now = site.data, K.now(site)
  if d.test and d.test > now then return end
  d.test = now+120
  local feeds = 0
  for i = 1, 2 do
    local y = i == 1 and -49 or -41
    local x = d.samples[i] and -24 or -14
    if not d.samples[i] then feeds = feeds+1 end
    mark(site, pos(-34,y), pos(x,y), SAFE, i == 2, 90)
    K.circle(site, pos(x,y), 1.3, SAFE, 90, true)
  end
  K.text(site, pos(-14,-45), msg("test", feeds), feeds > 0 and GAS or SAFE, 1, 120)
  -- Show the actual remaining paths, not which valves would be optimal.
  local seen = flood(d, { [SOURCE] = true }, false)
  for _, i in ipairs(d.links[SINK]) do
    local e = d.edges[i]
    local u = e.u == SINK and e.v or e.u
    if seen[u] and not blocked(d,i) then
      local v = SINK
      while u do
        K.line(site, node(u), node(v), { 1, 1, 1 }, 180, 6, 0.45)
        v, u = u, u ~= SOURCE and seen[u] or nil
      end
    end
  end
  K.say(site, msg("survey", feeds, d.approaches))
end

function H.lever(site, key, player, entity)
  local d = site.data
  local x, y = K.rel(site, entity.position)
  K.relever(site, key, x, y)
  if d.phase ~= "plan" and d.phase ~= "fire" then return end
  local sample = tonumber(key:match("^sample%-(%d)$"))
  local i = tonumber(key:match("^valve%-(%d+)$"))
  if sample and d.phase == "plan" then
    d.samples[sample] = not d.samples[sample]
    if d.demo[sample].valid then d.demo[sample].text = d.samples[sample] and msg("closed") or msg(sample == 1 and "liquid" or "gas") end
  elseif key == "flare" and d.phase == "plan" then
    d.flare = not d.flare
    local text = msg(d.flare and "armed" or "bypass")
    if d.flare_label.valid then d.flare_label.text = text end
    if d.bridge.valid then d.bridge.visible = not d.flare end
    K.say(site, text)
  elseif key == "ignite" and d.phase == "plan" then
    launch(site)
  elseif i and d.edges[i] then
    local group = d.phase == "plan" and d.marks or d.closed
    if not group[i] and d.used == LIMIT then player.print(msg("limit")); return end
    group[i] = not group[i]
    d.used = d.used + (group[i] and 1 or -1)
    if d.phase == "fire" and not group[i] then advance(site, K.now(site), true) else gauges(site) end
    if d.phase == "fire" and d.approaches == 0 then K.say(site, msg("cut")) end
  end
end

local function settle(site, player)
  local d, n, sections = site.data, 0, {}
  for i = 1, 4 do
    if not d.tanks[i] then return end
    sections[i] = d.tanks[i] == "saved"
    if sections[i] then n = n+1 end
  end
  if n == 0 then
    d.phase, d.next = "failed", nil
    local v = SINK
    -- Keep the actual first path of ignition visible for diagnosis.
    while v ~= SOURCE do
      local u = d.burning[v]
      K.line(site, node(u), node(v), HOT, 900, 8)
      v = u
    end
    K.say(site, msg("failed"))
    return
  end
  -- Keep the four verdicts visible at the entrance, even if the hall goes
  -- away. An old shift may only know "lost"; do not infer how it happened.
  site.sections, d.next = sections, nil
  site.result = { "", msg("score", n), "\n", msg(d.tanks[1], 1), " · ", msg(d.tanks[2], 2),
    "\n", msg(d.tanks[3], 3), " · ", msg(d.tanks[4], 4) }
  if not site.cargo.oil then d.extra_stacks = 2*(n-1) end -- pre-update contracts
  -- A pre-update vent did not record its operator. Passing nil to feat
  -- would credit bystanders or the whole roster for a personal action.
  if n == 4 and d.phase == "vent" and player and player.valid then K.feat(site, "oilfield-dry", player) end
  K.say(site, site.result)
  K.solve(site, player)
end

local function lose(site, i, reason)
  local d = site.data
  d.tanks[i] = reason
  K.explode(site, tank(i), 5, 100, "massive-explosion")
  signal(site, i)
end

local function linked(d) return not d.flare and not d.tanks[1] and not d.tanks[2] end

function H.action(site, player, action)
  local d = site.data
  if action == "pulse" and d.phase == "plan" then pulse(site)
  elseif action == "retry" and d.phase == "failed" then
    d.phase, d.closed, d.burning, d.tanks, d.marks = "plan", {}, {}, {}, {}
    d.used, d.next, d.slot, d.cut = 0, nil, nil, 0
    for i = 1, 4 do signal(site, i) end
    gauges(site)
    K.say(site, msg("reset"))
  elseif action == "vent" and d.phase == "fire" and d.approaches == 0 then
    d.phase, d.next = "vent", K.now(site)+180
    K.commit_finish(site, player) -- no more valve decisions during the flare
    for i, e in ipairs(d.edges) do
      if d.closed[i] then K.line(site, e.at, pos(25,-44), GAS, 180, 5, 0.6) end
    end
    K.say(site, msg("venting"))
  elseif d.phase == "relief" then
    local i = tonumber(action:match("^save([1-4])$"))
    if action == "dump" and linked(d) then
      lose(site, 1, "dumped")
      d.tanks[2] = "saved"
      signal(site, 2)
    elseif i and d.cut > 0 and not d.tanks[i] then
      if i <= 2 and linked(d) then player.print(msg("linked")); return end
      d.tanks[i], d.cut = "saved", d.cut-1
      signal(site, i)
    else return end
    settle(site, player)
  end
end

function H.tick(site, ctx)
  local d = site.data
  if not d.gas_marked then
    -- These two plain text markers belong to this hall's own render list.
    for _, r in ipairs(site.renders or {}) do
      if r.valid and r.type == "text" and (r.text == ">>" or r.text == "VV") then
        r.text = gas_mark(r.text == ">>")
      end
    end
    d.gas_marked = true
  end
  if not d.next or ctx.tick < d.next then return end
  if d.phase == "fire" then
    d.next = ctx.tick+K.ticks(12)
    if d.approaches > 0 then advance(site, ctx.tick, false) end
  elseif d.phase == "relief" then
    if not d.tanks[d.slot] then lose(site, d.slot, "burned") end
    d.slot, d.next = d.slot+1, ctx.tick+K.ticks(6)
    settle(site, ctx.players[1] and ctx.players[1].player)
  elseif d.phase == "vent" then
    for i = 1, 4 do d.tanks[i] = "saved"; signal(site, i) end
    settle(site, site.finisher and site.finisher.valid and site.finisher or nil)
  end
end

function H.solved(site)
  for i = 1, 4 do
    local at = tank(i)
    K.text(site, { at.x, at.y-3 }, msg(site.data.tanks[i], i), site.sections[i] and SAFE or HOT, 1, nil, true)
    if site.sections[i] then K.light(site, at, 2, SAFE, true) end
  end
end

function H.hud(site, _, flow)
  local d = site.data
  if flow.tags.phase ~= d.phase then flow.clear(); flow.tags = { phase = d.phase } end
  if d.phase == "plan" then K.station(flow, msg("plan", d.used, LIMIT, d.approaches), "pulse", msg("pulse"), msg("planning"))
  elseif d.phase == "fire" then
    local clear = d.approaches == 0
    K.station(flow, clear and msg("isolated") or msg("front", d.used, LIMIT, d.approaches, K.clock(d.next-K.now(site))),
      clear and "vent", msg("vent"))
  elseif d.phase == "vent" then K.station(flow, msg("venting"))
  elseif d.phase == "failed" then K.station(flow, msg("lost-all"), "retry", msg("retry"))
  elseif d.phase == "relief" then
    -- The front still crosses isolated tanks. Count down to the next tank
    -- actually in danger rather than asking the player to rescue a safe one.
    local slot = d.slot
    while d.tanks[slot] do slot = slot + 1 end
    local deadline = d.next + (slot - d.slot) * K.ticks(6)
    local pair = linked(d)
    K.station(flow, msg("left", d.cut, slot, K.clock(deadline-K.now(site))),
      pair and "dump", msg("dump"), pair and msg("linked"))
    for i = 1, 4 do
      local name = "tank" .. i
      local button = flow[name] or flow.add({ type = "button", name = name, tags = { pd_expedition = "act:save" .. i } })
      button.style.width = 46
      local state = d.tanks[i]
      button.caption = (state == "saved" and "+" or state and "X" or "") .. i
      button.enabled = not state and d.cut > 0 and (i > 2 or not pair)
      button.tooltip = state and msg(state, i) or i <= 2 and pair and msg("linked")
        or d.cut == 0 and msg("empty") or msg("isolate", i)
    end
  end
end

return H
