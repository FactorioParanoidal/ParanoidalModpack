-- The Citadel of the Hammer: four siege mortars shell the killing field. Red rings mark impacts.
-- Bunkers prevent targeting, not splash damage. Spike each mortar with its lever or lure its own
-- shells onto its ammunition feed pad. When all four are silent, the gate opens for the garrison.
local C = require("legendary.config")

local KIND = { name = "hammer", tier = "citadel", size = 160, weight = 1, relic = "pd-relic-hammer" }

local KEEP = { -20, -78, 19, -52 }
local MORTARS = { { -28, -60 }, { 25, -60 }, { -28, -44 }, { 25, -44 } }
local SALVO = 7
local MAX_LEAD = 5
local PAD_RADIUS, BLAST_RADIUS = 2.5, 3.5
local function msg(key, ...) return { "pd-legendary-hammer." .. key, ... } end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  local dirt = { "dirt-4", "dirt-5", "dirt-6", "dirt-7" }
  plan:fill(function() return rng.pick(dirt) end, -80, -80, 79, 79)
  -- the keep
  plan:fill("stone-path", KEEP[1], KEEP[2], KEEP[3], KEEP[4])
  plan:wall_ring(KEEP[1], KEEP[2], KEEP[3], KEEP[4], { { -1, KEEP[4] }, { 0, KEEP[4] }, { 1, KEEP[4] } })
  for x = -1, 1 do plan:put(C.WALL, x, KEEP[4], { force = "legend", invincible = true, locked = true, list = "gate" }) end
  plan:fill("refined-concrete", -6, -74, 5, -66)
  plan:vault(-2, -71)
  plan:vault(1, -71)
  -- mortars and their spike levers
  for i, m in ipairs(MORTARS) do
    plan:fill("concrete", m[1] - 2, m[2] - 2, m[1] + 4, m[2] + 4)
    plan:put("artillery-turret", m[1], m[2], { force = "legend", invincible = true, locked = true, sealed = true, key = "mortar-" .. i })
    plan:lever("spike-" .. i, m[1] + 4, m[2] + 1)
  end
  -- These 5x5 reservations fit between trench rows and bunker clearance areas.
  d.pads = {}
  for i = 1, #MORTARS do
    local x = i % 2 == 1 and -12 or 12
    local y = i <= 2 and 14 or 34
    plan:reserve(x - 2, y - 2, x + 2, y + 2)
    local pad = { x = x + 0.5, y = y + 0.5 }
    d.pads[i] = pad
    plan:disc("refined-concrete", pad.x, pad.y, PAD_RADIUS)
  end
  -- trenches (zig-zag wall runs) and bunkers
  d.bunkers = {}
  for row = 0, 5 do
    local y = 70 - row * 20
    local x = (row % 2 == 0) and rng.next(-60, -20) or rng.next(10, 50)
    for t = 0, 18 do plan:wall(x + t, y) end
    for t = 1, 6 do plan:wall(x, y - t) end
    -- bunkers: 5 x 5 rooms with a door to the south
    for _, bx in ipairs({ rng.next(-70, -40), rng.next(-25, 15), rng.next(35, 65) }) do
      local by = y - 10
      if plan:free(bx - 3, by - 3, 7, 7) then
        plan:wall_ring(bx - 2, by - 2, bx + 2, by + 2, { { bx, by + 2 } })
        plan:fill("rough-stone-path", bx - 1, by - 1, bx + 1, by + 1)
        d.bunkers[#d.bunkers + 1] = { bx - 1, by - 1, bx + 1, by + 1 }
      end
    end
  end
  -- decorations last: they take tiles
  plan:sprinkle({ "huge-scorchmark", "big-scorchmark", "medium-scorchmark" }, 140)
  d.spiked = {}
end

function KIND.built(site, K)
  K.text(site, K.abs(site, 0.5, 77), { "pd-legendary-hammer.sign" }, { 1, 0.6, 0.3 }, 1.6, nil, true)
  for _, b in ipairs(site.data.bunkers or {}) do
    K.keep(site, rendering.draw_rectangle({ surface = site.surface, left_top = K.abs(site, b[1], b[2]), right_bottom = K.abs(site, b[3] + 1, b[4] + 1),
      color = { 0, 0, 0, 0.35 }, filled = true, draw_on_ground = true }), true)
  end
  for i, pad in ipairs(site.data.pads or {}) do
    K.circle(site, K.abs(site, pad.x, pad.y), PAD_RADIUS, { 1, 0.8, 0.25, 0.9 }, nil, false, true)
    pad.label = K.text(site, K.abs(site, pad.x, pad.y - 3), { "pd-legendary-hammer.pad", i }, { 1, 0.8, 0.25 }, 1, nil, true)
    K.text(site, K.abs(site, MORTARS[i][1]+2, MORTARS[i][2]-1), tostring(i), { 1, 0.8, 0.25 }, 1.7, nil, true)
  end
end

local function in_bunker(d, rx, ry)
  for _, b in ipairs(d.bunkers or {}) do
    if rx >= b[1] and rx < b[3] + 1 and ry >= b[2] and ry < b[4] + 1 then return true end
  end
  return false
end

local function on_pad(pad, rx, ry)
  local dx, dy = rx - pad.x, ry - pad.y
  return dx * dx + dy * dy <= PAD_RADIUS * PAD_RADIUS
end

local function spike(site, i, K, counter)
  if not i or not MORTARS[i] then return end
  local d = site.data
  d.spiked = d.spiked or {}
  if d.spiked[i] then return end
  d.spiked[i] = true
  local n = 0
  for j = 1, #MORTARS do
    if d.spiked[j] then n = n + 1 end
  end
  local mortar = K.get(site, "mortar-" .. i)
  if mortar then K.effect(site, "big-explosion", mortar.position) end
  if d.pads then
    local pad = d.pads[i]
    if pad.label and pad.label.valid then pad.label.text = msg(counter and "wreck" or "manual", i) end
    K.circle(site, K.abs(site, pad.x, pad.y), PAD_RADIUS, { 0.2, 0.9, 0.5, 0.3 }, nil, true, true)
    site.sections = site.sections or {}
    site.sections[i] = counter
  end
  if counter then K.say(site, msg("hit", i, n, #MORTARS))
  else K.say(site, msg("spiked", n, #MORTARS)) end
  if n >= #MORTARS then
    local hit = 0
    for _, v in pairs(site.sections or {}) do if v then hit = hit + 1 end end
    if d.pads then
      site.result = { "pd-legendary-hammer.score", hit }
      if not (site.cargo and site.cargo.hammer) then d.extra_stacks = hit end
    end
    d.gate_open = true
    K.destroy_list(site, "gate")
    K.say(site, { "pd-legendary-hammer.gate" })
  end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  -- impacts
  for i = #(d.shells or {}), 1, -1 do
    local s = d.shells[i]
    if ctx.tick >= s.at then
      table.remove(d.shells, i)
      K.explode(site, s.pos, BLAST_RADIUS, 180, "big-artillery-explosion")
      local pad = s.mortar and d.pads and d.pads[s.mortar]
      if pad then
        local rx, ry = K.rel(site, s.pos)
        if on_pad(pad, rx, ry) then spike(site, s.mortar, K, true) end
      end
    end
  end
  if site.committed then
    if not KIND.pending(site) then K.solve(site, site.finisher and site.finisher.valid and site.finisher or nil) end
    return
  end
  if d.gate_open then
    -- the garrison
    if not d.garrison then
      d.garrison = true
      for n = 1, 8 do
        local name = n <= 2 and "bm_fake_human_rocket_4" or "bm_fake_human_pistol_gunner_4"
        local u = K.spawn(site, name, K.abs(site, math.random(-12, 12), -60), C.boss_tier(4))
          or K.spawn(site, "big-biter", K.abs(site, 0, -60), C.boss_tier(6))
        if u then
          site.lists = site.lists or {}
          site.lists.guardian = site.lists.guardian or {}
          table.insert(site.lists.guardian, u)
        end
      end
    end
    return
  end
  d.next_salvo = d.next_salvo or ctx.tick + K.ticks(SALVO)
  if ctx.tick < d.next_salvo then return end
  local on_time = ctx.tick - d.next_salvo < C.TICK_INTERVAL
  d.next_salvo = ctx.tick + K.ticks(SALVO)
  local previous = on_time and d.last or {}
  local elapsed = d.last_tick and ctx.tick - d.last_tick or 0
  local targets = {}
  d.last, d.last_tick = {}, ctx.tick
  for _, p in ipairs(ctx.players) do
    if (not p.char or p.char.valid) and p.inside and p.ry > KEEP[4] - 30 and not in_bunker(d, p.rx, p.ry) then
      targets[#targets + 1] = p
      d.last[p.player.index] = { x = p.pos.x, y = p.pos.y }
    end
  end
  for i = 1, #MORTARS do
    if not (d.spiked and d.spiked[i]) and #targets > 0 then
      local pad = d.pads and d.pads[i]
      local locked
      if pad then
        for _, p in ipairs(targets) do
          if on_pad(pad, p.rx, p.ry) then
            locked = K.abs(site, pad.x, pad.y)
            break
          end
        end
      end
      local p, vx, vy = nil, 0, 0
      if locked then
        K.line(site, K.abs(site, MORTARS[i][1]+2, MORTARS[i][2]+2), locked, { 1, 0.68, 0.1 }, 100, 4, 0.6)
      else
        p = targets[math.random(#targets)]
        local last = previous[p.player.index]
        if last and elapsed > 0 then
          vx, vy = (p.pos.x - last.x) / elapsed, (p.pos.y - last.y) / elapsed
        end
      end
      local speed = math.sqrt(vx * vx + vy * vy)
      local muzzle_target
      for n = 1, 2 do
        local flight = 110 + n * 8
        local lead, at = locked, locked
        if not locked then
          local lead_ticks = speed > 0 and math.min(flight, MAX_LEAD / speed) or flight
          lead = { x = p.pos.x + vx * lead_ticks, y = p.pos.y + vy * lead_ticks }
          at = { x = lead.x + math.random(-30, 30) / 10, y = lead.y + math.random(-30, 30) / 10 }
        end
        muzzle_target = muzzle_target or lead
        K.circle(site, at, BLAST_RADIUS, { 1, 0.15, 0.1, 0.35 }, flight + C.TICK_INTERVAL + 1, true)
        d.shells = d.shells or {}
        d.shells[#d.shells + 1] = { at = ctx.tick + flight, pos = at, mortar = i }
      end
      local mortar = K.get(site, "mortar-" .. i)
      if mortar then K.effect(site, "explosion-gunshot", mortar.position, muzzle_target) end
    end
  end
end

function KIND.pending(site) return #(site.data.shells or {}) > 0 end

function KIND.hud(site, player, flow, K)
  local d = site.data
  -- Already airborne rounds can still land in a bunker or after the last
  -- lever. Their real impact circles take precedence over the next salvo.
  local at, danger = player.physical_position
  for _, shell in ipairs(d.shells or {}) do
    if (not danger or shell.at < danger) and K.dist(at, shell.pos) <= BLAST_RADIUS then danger = shell.at end
  end
  if danger then K.station(flow, msg("dodge", K.clock(danger - K.now(site)))); return end
  if site.committed then K.station(flow, msg("incoming", #d.shells)); return end
  if d.gate_open then K.station(flow, msg("assault")); return end
  local x, y = K.rel(site, at)
  local target = in_bunker(d, x, y) and msg("cover") or ""
  for i, pad in ipairs(d.pads or {}) do
    if not d.spiked[i] and on_pad(pad, x, y) then target = msg("aim", i) end
  end
  local next_shot = d.next_salvo or K.now(site) + K.ticks(SALVO)
  K.station(flow, msg("next", K.clock(next_shot - K.now(site)), target))
end

function KIND.lever(site, key, player, entity, K)
  spike(site, tonumber(key:match("^spike%-(%d)$")), K, false)
end

function KIND.step(site, p, K)
  local d = site.data
  if site.committed or not d.gate_open then return end
  if p.rx >= -6 and p.rx < 6 and p.ry >= -74 and p.ry < -65 then
    if KIND.pending(site) then K.commit_finish(site, p.player)
    else K.solve(site, p.player) end
  end
end

return KIND
