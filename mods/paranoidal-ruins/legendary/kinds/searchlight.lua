-- The "Searchlight" vault: a stealth run. Searchlight cones sweep the yard; walls and crate stacks
-- block their view. Caught in a beam - alarm: guards run out of the guardhouses. The third alarm
-- locks the vault door for a while. Three breaker levers each switch off two searchlights.
local C = require("legendary.config")
local sight = require("legendary.sight")

local KIND = { name = "searchlight", tier = "trial", size = 96, weight = 1, relic = "pd-relic-all-seeing-eye" }

local RANGE, HALF_ANGLE, TAU = 26, 0.36, 2 * math.pi
local LIGHTS = {
  { -30, -30, 0.55 }, { 30, -30, -0.6 }, { -30, 30, -0.5 }, { 30, 30, 0.65 }, { 0, -20, 0.8 }, { 0, 22, -0.75 },
}
local BREAKERS = { { -42, -42, { 1, 3 } }, { 41, -42, { 2, 5 } }, { 41, 41, { 4, 6 } } }
local GUARDHOUSES = { { -40, 0 }, { 39, 0 } }
local ROMAN, CIRCUIT = { "I", "II", "III" }, {}
for i,b in ipairs(BREAKERS) do
  for _, light in ipairs(b[3]) do CIRCUIT[light] = i end
end
local function signal(key, ...) return { "pd-trail.beam-" .. key, ... } end

-- A reservation is not a solid tile. Flood the actual yard in layers of
-- increasing number of removable cover tiles, keeping fixed structures out
-- of the graph. The three switches only need an adjacent standing tile.
local function passages(walls)
  local function cell(x, y) return (y + 48) * 96 + x + 48 end
  local fixed, cover, targets = {}, {}, { [cell(0, 8)] = 1 }
  for _, l in ipairs(LIGHTS) do fixed[cell(l[1], l[2])] = true end
  local delta = { -96, -1, 1, 96 }
  for i, b in ipairs(BREAKERS) do
    local at = cell(b[1], b[2])
    fixed[at] = true
    for _, step in ipairs(delta) do targets[at + step] = i + 1 end
  end
  for key in pairs(walls) do
    local x, y = key:match("^(-?%d+),(-?%d+)$")
    x, y = tonumber(x), tonumber(y)
    local at = cell(x, y)
    if math.abs(x) <= 8 and math.abs(y) <= 8 or math.abs(y) <= 2 and
        (math.abs(x + 40) <= 2 or math.abs(x - 39) <= 2) then
      fixed[at] = true
    else
      cover[at] = key
    end
  end
  local start = cell(0, 45)
  local from, found, cut = { [start] = 0 }, {}, {}
  local wave, remaining = {start}, 1 + #BREAKERS
  while #wave > 0 do
    local later = {}
    while #wave > 0 do
      -- Exhaust the free component behind a cut before trying another
      -- equal-cost wall. Several goals can then share the same opening.
      local at = wave[#wave]
      wave[#wave] = nil
      local goal = targets[at]
      if goal and not found[goal] then
        local p = at
        while p ~= start do
          if cover[p] then cut[cover[p]] = true end
          p = from[p]
        end
        found[goal], remaining = true, remaining - 1
        if remaining == 0 then return cut end
      end
      for _, step in ipairs(delta) do
        local n = at + step
        if not from[n] and not fixed[n] then
          local x, y = n % 96 - 48, math.floor(n / 96) - 48
          if (x >= -45 and x <= 44 and y >= -45 and y <= 44) or (y == 45 and math.abs(x) <= 1) then
            from[n] = at
            local queue = cover[n] and later or wave
            queue[#queue+1] = n
          end
        end
      end
    end
    wave = later
  end
end

local function clear_passages(plan, deferred)
  -- The mouth was reserved before scattering cover. Put the harmless
  -- candidates back: a previously connected yard must lose nothing.
  for _, p in ipairs(deferred) do plan.walls[p.key] = true end
  local cut = passages(plan.walls)
  for _, p in ipairs(deferred) do
    plan.occ[p.key], plan.walls[p.key] = nil, nil
    if cut and not cut[p.key] then plan:wall(p.x, p.y) end
  end
  if not cut then plan.missing_control = "yard"; return end
  if not next(cut) then return end
  local keep = {}
  for _, e in ipairs(plan.entities) do
    local key = math.floor(e.x) .. "," .. math.floor(e.y)
    if e.name == C.WALL and cut[key] then
      plan.walls[key], plan.occ[key] = nil, nil
    else
      keep[#keep+1] = e
    end
  end
  plan.entities = keep
end

-- Old halls have no cover list. Only a recorded interior wall that is still
-- our locked, invulnerable wall can be cut. Never rebuild a live room.
local function repair_passages(site, K)
  local d = site.data
  d.checked_yard = true
  local cut = passages(d.walls)
  if not (cut and next(cut)) then return end
  local surface = K.surface(site)
  for key in pairs(cut) do
    local x, y = key:match("^(-?%d+),(-?%d+)$")
    local pos = K.abs(site, tonumber(x) + 0.5, tonumber(y) + 0.5)
    local wall = surface.find_entity(C.WALL, pos)
    if wall and wall.force.name == C.FORCE and not wall.destructible and not wall.minable_flag
        and wall.destroy() then d.walls[key] = nil end
  end
  for _, l in ipairs(d.lights) do l.horizon = nil end
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill(function(x, y) return ((x * 7 + y * 3) % 11 == 0) and "dirt-6" or "concrete" end, -48, -48, 47, 47)
  plan:wall_ring(-46, -46, 45, 45, { { -1, 45 }, { 0, 45 }, { 1, 45 } })
  -- Fixed equipment must take priority over random cover. Assign angles
  -- after the cover draws to retain the layout's seed sequence.
  for i, l in ipairs(LIGHTS) do
    plan:put("small-lamp", l[1], l[2], { force = "legend", invincible = true, locked = true, key = "light-" .. i })
  end
  -- Keep the controls and the approach clear of random cover in new halls.
  local deferred, seen = {}, {}
  if site.parent then
    for i, b in ipairs(BREAKERS) do
      plan:lever("breaker-" .. i, b[1], b[2])
      plan:reserve(b[1]-1, b[2]-1, b[1]+1, b[2]+1)
    end
    plan:reserve(-1, 8, 0, 10)
    plan:reserve(-1, 41, 1, 44)
  end
  -- crate stacks and wall stubs: cover from the searchlights
  for _ = 1, 46 do
    local x, y = rng.next(-42, 40), rng.next(-42, 40)
    if math.abs(x) > 9 or math.abs(y) > 9 then
      local horizontal = rng.chance(0.5)
      local len = rng.next(2, 5)
      for t = 0, len - 1 do
        local wx, wy = horizontal and x + t or x, horizontal and y or y + t
        if site.parent and math.abs(wx) <= 1 and wy >= 41 and wy <= 44 then
          local key = wx .. "," .. wy
          if not seen[key] then
            deferred[#deferred+1] = { key=key, x=wx, y=wy }
            seen[key] = true
          end
        elseif plan:free(wx, wy, 1, 1) and (math.abs(wx) > 8 or math.abs(wy) > 8) then plan:wall(wx, wy) end
      end
    end
  end
  -- the vault building
  plan:fill("lab-dark-2", -7, -7, 6, 6)
  plan:wall_ring(-8, -8, 7, 7, { { -1, 7 }, { 0, 7 } })
  -- The door is initially open. Only a lockdown needs physical walls.
  plan:vault(-3, -3)
  plan:vault(2, -3)
  d.lights = {}
  for i, l in ipairs(LIGHTS) do
    d.lights[i] = { x = l[1] + 0.5, y = l[2] + 0.5, a = rng.next() * TAU, w = l[3], on = true }
  end
  d.breakers = {}
  for i, b in ipairs(BREAKERS) do
    if not site.parent then plan:lever("breaker-" .. i, b[1], b[2]) end
    d.breakers[i] = b[3]
  end
  for _, g in ipairs(GUARDHOUSES) do
    plan:wall_ring(g[1] - 2, g[2] - 2, g[1] + 2, g[2] + 2, { { g[1] + (g[1] < 0 and 2 or -2), g[2] } })
  end
  if site.parent then
    clear_passages(plan, deferred)
    d.checked_yard = true
  end
  d.walls = plan.walls
  d.alarms = 0
end

local function set_door(site, K, closed)
  local d = site.data
  -- A rehearsal uses only the electronic interlock, never real gates.
  if site.training then d.door_closed = false; return end
  if closed then
    -- The next three alarms can occur before a previous lockdown ends.
    for x = -1, 0 do
      local key = x .. ",7"
      local free = not site.parent or K.surface(site).can_place_entity({ name = C.WALL,
        position = K.abs(site, x + 0.5, 7.5), force = C.FORCE })
      if free and not d.walls[key] and K.place(site, C.WALL, x + 0.5, 7.5,
        { force = "legend", invincible = true, locked = true, list = "door" }) then
        d.walls[key] = true
      end
    end
  else
    K.destroy_list(site, "door")
    for x = -1, 0 do d.walls[x .. ",7"] = nil end
  end
  d.door_closed = closed and (not site.parent or (d.walls["-1,7"] and d.walls["0,7"]) == true)
  if site.parent then
    for _, l in ipairs(d.lights) do l.horizon = nil end
  end
end

local function illuminate(d, l)
  l.horizon = l.horizon or sight.horizon(d.walls, l.x, l.y, RANGE)
  local v = sight.strip(l.horizon, l.a, HALF_ANGLE)
  l.arc.orientation = 0
  l.arc.vertices = v
  return v
end

-- Reconstruct only from live circuits, including rooms saved mid-run.
local function mark_circuits(site,K)
  local d = site.data
  d.signs = {}
  for i,b in ipairs(BREAKERS) do
    if d.breakers[i] then
      local color = {0.52,0.87,1}
      local signs = { K.text(site,K.abs(site,b[1]+0.5,b[2]-1),ROMAN[i],color,1.3,nil,true) }
      for _, j in ipairs(d.breakers[i]) do
        local lamp = d.lights[j]
        signs[#signs+1] = K.text(site,K.abs(site,lamp.x,lamp.y-1.6),ROMAN[i],color,1.1,nil,true)
      end
      d.signs[i] = signs
    end
  end
end

function KIND.built(site, K)
  set_door(site, K, false)
  if site.parent then mark_circuits(site,K) end
  local d = site.data
  for i, l in ipairs(d.lights) do
    l.arc = K.cone(site, K.abs(site, l.x, l.y), RANGE, l.a, HALF_ANGLE)
    l.relative = true
    if site.parent then illuminate(d, l) end
    l.glow = K.light(site, K.abs(site, l.x, l.y), 1.2, { 1, 1, 0.7 }, true)
    local lamp = K.get(site, "light-" .. i)
    if lamp then lamp.disabled_by_script = false end
  end
  K.text(site, K.abs(site, 0, 47), { "pd-legendary-searchlight.sign" }, { 0.8, 0.9, 1 }, 1.4, nil, true)
end

local function angle_diff(a, b)
  local d = (a - b) % TAU
  if d > math.pi then d = d - TAU end
  return math.abs(d)
end

local function alarm(site, ctx, K, p)
  local d = site.data
  d.alarms = d.alarms + 1
  d.alarm_until = ctx.tick + K.ticks(25)
  local name = p.player.name
  K.say(site, name ~= "" and { "pd-legendary-searchlight.alarm", name, d.alarms }
    or { "pd-legendary-searchlight.alarm-anonymous", d.alarms })
  K.sound(site, "utility/alert_destroyed", p.pos)
  for _, g in ipairs(site.training and {} or GUARDHOUSES) do
    for _ = 1, 2 + math.min(3, d.alarms) do
      local guard = K.spawn(site, "bm_fake_human_pistol_gunner_2", K.abs(site, g[1], g[2]), C.boss_tier(3))
        or K.spawn(site, "medium-biter", K.abs(site, g[1], g[2]), C.boss_tier(3))
      if guard then
        site.lists = site.lists or {}
        site.lists.guardian = site.lists.guardian or {}
        table.insert(site.lists.guardian, guard)
        K.attack(guard, p.char)
      end
    end
  end
  if d.alarms % 3 == 0 then
    set_door(site, K, true)
    d.lockdown_until = ctx.tick + K.ticks(90)
    K.say(site, { site.training and "pd-practice.lock" or d.door_closed and "pd-legendary-searchlight.lockdown" or "pd-hall.beam-lock", math.floor(K.ticks(90) / 60) })
  end
end

local function exposed(site, fans, x, y, K)
  for i, l in ipairs(site.data.lights) do
    if l.on then
      local dx, dy = x - l.x, y - l.y
      if site.parent then
        if sight.contains(fans[i], dx, dy) then return i end
      elseif dx * dx + dy * dy < RANGE * RANGE and angle_diff(math.atan2(dy, dx), l.a) < HALF_ANGLE
          and not K.blocked(site, l.x, l.y, x, y) then return true end
    end
  end
  return false
end

-- A shared rendezvous point, not immunity. Its colour changes with the very
-- same sweep that can catch the second player. One expiring mark per hall.
local function clear_mark(d)
  local m = d.mark
  if m and m.ring.valid then m.ring.destroy() end
  if m and m.label and m.label.valid then m.label.destroy() end
  d.mark = nil
end

function KIND.action(site, player, action, K)
  if action ~= "mark" or not site.parent or not K.inside(site, player.physical_position) then return end
  local d, pos = site.data, player.physical_position
  clear_mark(d)
  d.mark = { pos = pos, ring = K.circle(site, pos, 1, { 1, 0.9, 0.5 }, 900, false) }
end

function KIND.hud(site, _, flow, K)
  local d, now = site.data, K.now(site)
  local status = { "pd-hall.beam-total", d.alarms }
  if d.lockdown_until then status = { "pd-hall.beam-locked", K.clock(d.lockdown_until - now) }
  elseif d.alarm_until then status = { site.training and "pd-practice.alarm" or "pd-hall.beam-alarm", K.clock(d.alarm_until - now) } end
  local tip = { "", { "pd-hall.beam-tip" }, "\n", signal("circuits") }
  local m = d.mark
  if m and m.last_shadow then tip[#tip+1] = signal("interval",string.format("%.1f",m.last_shadow/60)) end
  K.station(flow, status, "mark", { "pd-hall.beam-mark" }, tip)
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if site.parent and not d.checked_yard then repair_passages(site, K) end
  if site.parent and not d.signs then mark_circuits(site,K) end
  if d.lockdown_until and ctx.tick >= d.lockdown_until then
    d.lockdown_until = nil
    set_door(site, K, false)
    K.say(site, { "pd-legendary-searchlight.unlocked" })
  end
  local dt, fans = C.TICK_INTERVAL / 60, site.parent and {}
  for i, l in ipairs(d.lights) do
    if l.on then
      l.a = (l.a + l.w * dt) % TAU
      if not (l.arc and l.arc.valid) then
        l.arc = K.cone(site, K.abs(site, l.x, l.y), RANGE, l.a, HALF_ANGLE)
        l.relative = true
      elseif not l.relative then
        -- Convert an existing world-space polygon once, in place.
        l.arc.target = K.abs(site, l.x, l.y)
        l.arc.vertices = K.cone_vertices(RANGE, HALF_ANGLE)
        l.relative = true
      end
      if site.parent then fans[i] = illuminate(d, l) else l.arc.orientation = l.a / TAU end
    end
  end
  local m = d.mark
  if m and not m.ring.valid then clear_mark(d)
  elseif m then
    local source = exposed(site, fans, m.pos.x - site.x, m.pos.y - site.y, K)
    local lit = not not source
    if m.lit ~= lit or m.source ~= source then
      -- Report a measured dark interval, never a promise about the next sweep.
      if not lit then m.shadow = ctx.tick
      elseif m.shadow then m.last_shadow, m.shadow = ctx.tick-m.shadow, nil end
      m.lit, m.source = lit, source
      local tint = lit and { 1, 0.3, 0.2 } or { 0.3, 1, 0.6 }
      m.ring.color = tint
      local text = lit and signal("source",ROMAN[CIRCUIT[source]]) or { "pd-hall.beam-clear" }
      if m.label and m.label.valid then m.label.text, m.label.color = text, tint
      else m.label = K.text(site, { m.pos.x, m.pos.y - 1.4 }, text, tint, 1, math.max(1, m.ring.time_to_live)) end
    end
  end
  -- guards go home when the alarm ends
  if d.alarm_until and ctx.tick >= d.alarm_until then
    d.alarm_until = nil
    K.destroy_list(site, "guardian")
  end
  if d.alarm_until then return end
  for _, p in ipairs(ctx.players) do
    local source = p.inside and exposed(site, fans, p.rx, p.ry, K)
    if source then
      if site.parent then
        local i = CIRCUIT[source]
        local switch = BREAKERS[i]
        K.float(site,p.pos,signal("source",ROMAN[i]),{1,0.48,0.28})
        K.circle(site,K.abs(site,switch[1]+0.5,switch[2]+0.5),2,{1,0.48,0.28},180,false)
      end
      alarm(site, ctx, K, p)
      return
    end
  end
end

function KIND.sleep(site)
  if site.parent then clear_mark(site.data) end
end

KIND.lost = KIND.sleep

function KIND.solved(site, K)
  if not site.parent then return end
  clear_mark(site.data)
  if site.data.lockdown_until then set_door(site, K, false) end
  for _, l in ipairs(site.data.lights) do l.horizon = nil end
end

function KIND.lever(site, key, player, entity, K)
  local i = tonumber(key:match("^breaker%-(%d)$"))
  local d = site.data
  if not i or not d.breakers[i] then return end
  for _, li in ipairs(d.breakers[i]) do
    local l = d.lights[li]
    l.on = false
    if l.arc and l.arc.valid then l.arc.visible = false end
    if l.glow and l.glow.valid then l.glow.visible = false end
    local lamp = K.get(site, "light-" .. li)
    if lamp then lamp.disabled_by_script = true end
  end
  d.breakers[i] = nil
  if d.signs and d.signs[i] then
    for _, sign in ipairs(d.signs[i]) do
      if sign.valid then sign.text, sign.color = ROMAN[i] .. " ×", {0.45,0.65,0.55} end
    end
  end
  K.say(site, { "pd-legendary-searchlight.breaker" })
end

function KIND.step(site, p, K)
  if p.rx > -7 and p.rx < 7 and p.ry > -7 and p.ry < 7 then
    -- If someone occupies the doorway, don't wall them in. The timed
    -- interlock still applies to the vault even if either wall failed.
    if site.parent and site.data.lockdown_until then return end
    if site.parent then
      local off = 0
      for i = 1, #BREAKERS do if not site.data.breakers[i] then off = off+1 end end
      site.result = signal("result",site.data.alarms,off)
    end
    if site.data.alarms == 0 then K.feat(site, "searchlight-ghost", p.player) end
    K.solve(site, p.player)
  end
end

return KIND
