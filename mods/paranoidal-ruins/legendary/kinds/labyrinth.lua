-- Labyrinth of the Minotaur: an untouchable maze that rebuilds itself, ballistas glowing red in the
-- wall pillars (hide behind corners: their bolts are stopped by walls), and the Minotaur that hunts by the sound
-- of steps. Four levers in far dead ends silence the ballistas and open the sanctum; killing the
-- Minotaur opens it too. The reward waits in the sanctum.
local C = require("legendary.config")
local MZ = require("legendary.maze")

local KIND = { name = "labyrinth", tier = "trial", size = 128, weight = 1.2, relic = "pd-relic-daedalus-workshop", requires_enemy_bases = true }

local N, CELL, X0 = 30, 4, -60
local SANCTUM = { 13, 16 }            -- sanctum cells i, j in [13, 16]
local ENTRY = { 14, 29 }
local DOOR = { -3, 8, 3, 8 }          -- door tiles (x1, y, x2, y)

local function sanctum_cell(i, j) return i >= SANCTUM[1] and i <= SANCTUM[2] and j >= SANCTUM[1] and j <= SANCTUM[2] end

local function cell_center(i, j) return X0 + CELL * i + 2.5, X0 + CELL * j + 2.5 end

local door1, door2 = MZ.edge(14, 16, 14, 17), MZ.edge(15, 16, 15, 17)

local function quadrant(rx, ry)
  if rx < 0 then return ry < 0 and 1 or 3 end
  return ry < 0 and 2 or 4
end

-- Before the doors open the sanctum is not a shortcut between corridors.
-- Prefer a dead end; a quadrant with only loops still gets its own lever.
local function lever_cells(open)
  local dist, best, fallback = MZ.distances(N, open, ENTRY), {}, {}
  for i = 0, N - 1 do
    for j = 0, N - 1 do
      local k = dist[i * N + j]
      if k and k > 0 then
        local q = quadrant(cell_center(i, j))
        local choice = MZ.degree(N, open, i, j) == 1 and best or fallback
        if not choice[q] or k > choice[q].k then choice[q] = { k = k, i = i, j = j } end
      end
    end
  end
  for q = 1, 4 do best[q] = best[q] or fallback[q] end
  return best
end

function KIND.layout(plan, site)
  local rng = plan.rng
  local d = site.data
  plan:fill("concrete", -64, -64, 63, 63)
  plan:fill("stone-path", X0, X0, X0 + N * CELL, X0 + N * CELL)
  plan:fill(function(x, y) return ((x + y) % 2 == 0) and "black-refined-concrete" or "refined-concrete" end, -7, -7, 7, 7)
  plan:fill("red-refined-concrete", -1, -1, 0, 0)
  local open = MZ.generate(N, rng, ENTRY, sanctum_cell)
  MZ.loops(N, open, rng, 0.06, sanctum_cell)
  local best = lever_cells(open)
  -- sanctum: one room without inner walls
  for i = SANCTUM[1], SANCTUM[2] do
    for j = SANCTUM[1], SANCTUM[2] do
      if i < SANCTUM[2] then open[MZ.edge(i, j, i + 1, j)] = true end
      if j < SANCTUM[2] then open[MZ.edge(i, j, i, j + 1)] = true end
    end
  end
  -- the door edge is open in the graph but closed by the door walls
  open[door1], open[door2] = true, true
  d.open = open

  -- walls: pillars, closed edges and the border; the door is a separate list
  local door = {}
  for x = DOOR[1], DOOR[3] do door[x .. "," .. DOOR[2]] = true end
  for a = 0, N do
    for b = 0, N do
      local x, y = X0 + CELL * a, X0 + CELL * b
      local inner = a > SANCTUM[1] and a <= SANCTUM[2] and b > SANCTUM[1] and b <= SANCTUM[2]
      if not inner and not door[x .. "," .. y] then plan:wall(x, y) end
    end
  end
  for i = 0, N - 1 do
    for j = -1, N - 1 do
      -- vertical neighbours (i, j) - (i, j + 1); j = -1 is the top border
      local e = j >= 0 and j < N - 1 and MZ.edge(i, j, i, j + 1) or nil
      local border = j == -1 or j == N - 1
      local entry = (j == N - 1 and i == ENTRY[1])
      if (border and not entry) or (e and not open[e]) then
        for t = 1, 3 do plan:wall(X0 + CELL * i + t, X0 + CELL * (j + 1)) end
      end
    end
  end
  for j = 0, N - 1 do
    for i = -1, N - 1 do
      local e = i >= 0 and i < N - 1 and MZ.edge(i, j, i + 1, j) or nil
      local border = i == -1 or i == N - 1
      if border or (e and not open[e]) then
        for t = 1, 3 do plan:wall(X0 + CELL * (i + 1), X0 + CELL * j + t) end
      end
    end
  end
  for x = DOOR[1], DOOR[3] do plan:wall(x, DOOR[2], C.WALL, "door") end
  d.levers, d.lever_total = {}, 0
  for q = 1, 4 do
    local b = best[q]
    if b then
      local cx, cy = cell_center(b.i, b.j)
      if plan:lever("lever-" .. q, math.floor(cx), math.floor(cy)) then
        d.levers[q] = false
        d.lever_total = d.lever_total + 1
      end
    end
  end

  -- ballistas replace wall pillars
  d.ballistas = {}
  local pillars = {}
  for a = 1, N - 1 do
    for b = 1, N - 1 do
      local near_sanctum = a >= SANCTUM[1] - 1 and a <= SANCTUM[2] + 2 and b >= SANCTUM[1] - 1 and b <= SANCTUM[2] + 2
      local near_entry = b >= N - 3 and a >= ENTRY[1] - 2 and a <= ENTRY[1] + 3
      if not near_sanctum and not near_entry then pillars[#pillars + 1] = { a, b } end
    end
  end
  rng.shuffle(pillars)
  for k = 1, 26 do
    local p = pillars[k]
    local x, y = X0 + CELL * p[1], X0 + CELL * p[2]
    d.ballistas[#d.ballistas + 1] = { x = x + 0.5, y = y + 0.5, q = quadrant(x, y), next = 0 }
  end

  -- sanctum: the reward and two braziers of light
  plan:vault(-2, -1)
  plan:vault(1, -1)
  d.walls = plan.walls
  d.minotaur_cell = { 2, 2 }
  d.shift_every = 300
end

function KIND.built(site, K)
  for _, b in ipairs(site.data.ballistas) do K.light(site, K.abs(site, b.x, b.y), 0.6, { 1, 0.15, 0.1 }, true) end
  K.light(site, K.abs(site, 0, 0), 3, { 1, 0.8, 0.3 }, true)
  K.text(site, K.abs(site, -2.5, 61), { "pd-legendary-labyrinth.gate" }, { 1, 0.8, 0.4 }, 1.6, nil, true)
end

-- Minotaur ---------------------------------------------------------------------------------

local function random_far_cell(site, from_rx, from_ry)
  local best, best_d
  for _ = 1, 8 do
    local i, j = math.random(0, N - 1), math.random(0, N - 1)
    if not sanctum_cell(i, j) then
      local cx, cy = cell_center(i, j)
      local dd = (cx - from_rx) ^ 2 + (cy - from_ry) ^ 2
      if not best_d or dd > best_d then best, best_d = { cx, cy }, dd end
    end
  end
  return best or { cell_center(ENTRY[1], ENTRY[2]) }
end

local function spawn_minotaur(site, K)
  local d = site.data
  local cx, cy = cell_center(d.minotaur_cell[1], d.minotaur_cell[2])
  local unit = K.spawn(site, "big-biter", K.abs(site, cx, cy), C.boss_tier(12))
  if not unit then d.retry_spawn = K.now(site) + 60; return end
  d.retry_spawn = nil
  site.ents = site.ents or {}
  site.ents.minotaur = unit
  site.lists = site.lists or {}
  site.lists.guardian = site.lists.guardian or {}
  table.insert(site.lists.guardian, unit)
  K.watch(site, unit, "minotaur")
  rendering.draw_text({ text = { "pd-legendary-labyrinth.minotaur" }, surface = site.surface, target = { entity = unit, offset = { 0, -2.2 } },
    color = { 1, 0.3, 0.2 }, scale = 1.4, alignment = "center" })
  d.minotaur_alive = true
  d.mode = "roam"
  d.next_roam = 0
end

local function open_door(site, K, message)
  local d = site.data
  if d.door_open then return end
  d.door_open = true
  K.destroy_list(site, "door")
  for x = DOOR[1], DOOR[3] do d.walls[x .. "," .. DOOR[2]] = nil end
  K.say(site, message)
  K.sound(site, "utility/game_won", K.abs(site, 0, 8))
end

local function minotaur_tick(site, ctx, K)
  local d = site.data
  local unit = site.ents and site.ents.minotaur
  if not (unit and unit.valid) then return end
  local mpos = unit.position
  local mrx, mry = mpos.x - site.x, mpos.y - site.y
  d.last = d.last or {}
  local target, target_p, best
  for _, p in ipairs(ctx.players) do
    local id = p.player.index
    if d.hunt and id == d.hunt.player then target_p = p end
    local last = d.last[id]
    local sampled = last and last.tick == ctx.tick - C.TICK_INTERVAL
    local moved = sampled and ((p.pos.x - last.x) ^ 2 + (p.pos.y - last.y) ^ 2) > 0.04
    p.sampled = sampled
    last = last or {}
    last.x, last.y, last.tick = p.pos.x, p.pos.y, ctx.tick
    d.last[id] = last
    p.moved = moved
    local distance = (p.pos.x - mpos.x) ^ 2 + (p.pos.y - mpos.y) ^ 2
    if not d.hunt and moved and distance < 30 * 30 and p.inside and ctx.tick >= (d.calm_until or 0)
        and (not site.parent or not best or distance < best or distance == best and id < target.player.index) then
      target, best = p, distance
    end
  end
  if target then
    d.hunt = { player = target.player.index, still = 0 }
    d.mode = "hunt"
    K.attack(unit, target.char)
    target.player.print({ "pd-legendary-labyrinth.hunt" }, { color = { 1, 0.3, 0.2 } })
    K.sound(site, "utility/alert_destroyed", target.pos)
    return
  end
  if d.hunt then
    -- The lever overrides hearing distance for two seconds, never absence.
    if target_p and target_p.inside and ctx.tick < (d.hunt.lure_until or 0) then return end
    local far = not target_p or (site.parent or d.hunt.lure_until) and not target_p.inside
      or ((target_p.pos.x - mpos.x) ^ 2 + (target_p.pos.y - mpos.y) ^ 2) > 45 * 45
    if target_p and (not site.parent or target_p.sampled) then
      d.hunt.still = target_p.moved and 0 or d.hunt.still + C.TICK_INTERVAL
    end
    if far or d.hunt.still >= 120 then
      if target_p and not far then target_p.player.print({ "pd-legendary-labyrinth.lost" }) end
      d.hunt = nil
      d.mode = "roam"
      d.calm_until = ctx.tick + 300
      local dest = random_far_cell(site, mrx, mry)
      K.go(unit, K.abs(site, dest[1], dest[2]), defines.distraction.none)
      d.next_roam = ctx.tick + 900
    end
    return
  end
  if ctx.tick >= (d.next_roam or 0) then
    local dest = random_far_cell(site, mrx, mry)
    K.go(unit, K.abs(site, dest[1], dest[2]), defines.distraction.none)
    d.next_roam = ctx.tick + 600 + math.random(0, 600)
  end
end

-- Ballistas --------------------------------------------------------------------------------

local function ballista_tick(site, ctx, K)
  local d = site.data
  local aimed = 0
  for _, b in ipairs(d.ballistas) do
    if d.levers[b.q] then
      b.aim = nil
    elseif b.aim and ctx.tick >= b.aim.at then
      local dx, dy = b.aim.x - b.x, b.aim.y - b.y
      local len = math.sqrt(dx * dx + dy * dy)
      if len > 0.5 then
        local from = K.abs(site, b.x + dx / len * 1.2, b.y + dy / len * 1.2)
        local to = K.abs(site, b.x + dx / len * 40, b.y + dy / len * 40)
        K.bolt(site, from, to, 0.8)
      end
      b.aim = nil
    elseif not b.aim and ctx.tick >= b.next and aimed < 5 then
      for _, p in ipairs(ctx.players) do
        local dx, dy = p.rx - b.x, p.ry - b.y
        if p.inside and dx * dx + dy * dy < 22 * 22 and not K.blocked(site, b.x, b.y, p.rx, p.ry) then
          b.aim = { x = p.rx, y = p.ry, at = ctx.tick + 42 }
          b.next = ctx.tick + 150 + math.random(0, 90)
          K.line(site, K.abs(site, b.x, b.y), p.pos, { 1, 0.1, 0.1, 0.8 }, 42, 2, 0.4)
          aimed = aimed + 1
          break
        end
      end
    end
  end
end

-- Shifting walls -----------------------------------------------------------------------------

local OCCUPANTS = { "character", "unit", "car", "spider-vehicle" }
local WALL = { force = "legend", invincible = true, locked = true }

-- A horizontal graph edge crosses a vertical strip of three wall tiles.
local function segment(site, surface, edge)
  local kind, i, j = edge:match("^(%a):(%d+):(%d+)$")
  i, j = tonumber(i), tonumber(j)
  local di, dj = kind == "h" and 1 or 0, kind == "v" and 1 or 0
  if sanctum_cell(i, j) or sanctum_cell(i + di, j + dj) then return end
  if dj == 1 and (i == 14 or i == 15) and j == 17 then return end
  local x, y = X0 + CELL * (i + di) + dj, X0 + CELL * (j + dj) + di
  local ax, ay = site.x + x, site.y + y
  local area = { { ax, ay }, { ax + 1 + 2 * dj, ay + 1 + 2 * di } }
  if surface.count_entities_filtered({ area = area, type = OCCUPANTS, limit = 1 }) > 0 then return end
  return { edge = edge, x = x, y = y, dx = dj, dy = di, a = i * N + j, b = (i + di) * N + j + dj }
end

local function mark_segment(site, K, s, wall)
  for t = 0, 2 do
    local x, y = s.x + t * s.dx, s.y + t * s.dy
    site.data.walls[x .. "," .. y] = wall
    K.effect(site, "explosion-hit", K.abs(site, x + 0.5, y + 0.5))
  end
end

local function swap(site, K, surface, opening, closing)
  -- Do not commit the graph or remove the old wall until all three new
  -- tiles exist. A failed placement leaves the original passage intact.
  local placed = {}
  for t = 0, 2 do
    local wall = K.place(site, C.WALL, closing.x + t * closing.dx + 0.5, closing.y + t * closing.dy + 0.5, WALL)
    if not wall then
      for _, w in ipairs(placed) do w.destroy() end
      return false
    end
    placed[#placed + 1] = wall
  end
  local x, y = site.x + opening.x, site.y + opening.y
  local area = { { x + 0.1, y + 0.1 }, { x + 2 * opening.dx + 0.9, y + 2 * opening.dy + 0.9 } }
  local removed = {}
  for _, wall in pairs(surface.find_entities_filtered({ area = area, name = C.WALL, force = C.FORCE })) do
    local at = wall.position
    if wall.destroy() then removed[#removed + 1] = at
    elseif site.parent then
      -- Never cut the existing path if its replacement did not open.
      for _, w in ipairs(placed) do w.destroy() end
      for _, pos in ipairs(removed) do K.place(site, C.WALL, pos.x-site.x, pos.y-site.y, WALL) end
      return false
    end
  end
  site.data.open[opening.edge], site.data.open[closing.edge] = true, nil
  mark_segment(site, K, opening, nil)
  mark_segment(site, K, closing, true)
  return true
end

local function shift(site, K)
  local d, surface = site.data, K.surface(site)
  local swaps = 0
  for _ = 1, 60 do
    if swaps >= 10 then break end
    local horizontal = math.random() < 0.5
    local i = math.random(0, horizontal and N - 2 or N - 1)
    local j = math.random(0, horizontal and N - 1 or N - 2)
    local e = horizontal and MZ.edge(i, j, i + 1, j) or MZ.edge(i, j, i, j + 1)
    local opening = not d.open[e] and segment(site, surface, e)
    if opening then
      local path = MZ.path(N, d.open, opening.a, opening.b, not d.door_open and door1, not d.door_open and door2)
      -- Sample without replacement. This is uniform among free segments,
      -- but usually needs only one occupancy query instead of the whole path.
      while path and #path > 0 do
        local index = math.random(#path)
        local closing = segment(site, surface, path[index])
        if closing then
          if swap(site, K, surface, opening, closing) then swaps = swaps + 1 end
          break
        end
        path[index] = path[#path]
        path[#path] = nil
      end
    end
  end
  if swaps > 0 then K.say(site, { "pd-legendary-labyrinth.shift" }) end
end

-- Hooks -------------------------------------------------------------------------------------

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.minotaur_alive == nil and ctx.tick >= (d.retry_spawn or 0) then spawn_minotaur(site, K) end
  if not d.next_shift then d.next_shift = ctx.tick + K.ticks(d.shift_every) end
  if not d.warned and ctx.tick >= d.next_shift - 300 then
    d.warned = true
    -- A site may have slept through the warning window.
    d.next_shift = math.max(d.next_shift, ctx.tick + 300)
    K.say(site, { "pd-legendary-labyrinth.shift-warning" }, 0)
  end
  if ctx.tick >= d.next_shift then
    shift(site, K)
    d.next_shift = ctx.tick + K.ticks(d.shift_every)
    d.warned = false
  end
  minotaur_tick(site, ctx, K)
  ballista_tick(site, ctx, K)
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  local now, unit = K.now(site), K.get(site, "minotaur")
  local risk
  if d.hunt and now < (d.hunt.lure_until or 0) then
    risk = { "pd-hall.maze-noise", K.clock(d.hunt.lure_until - now) }
  elseif d.door_open then risk = { "pd-hall.maze-door" }
  elseif d.hunt and d.hunt.player == player.index then
    risk = { "pd-hall.maze-still", K.clock(120 - d.hunt.still) }
  elseif d.hunt then risk = { "pd-hall.maze-lured" }
  elseif unit and now >= (d.calm_until or 0) and K.dist(unit.position, player.physical_position) < 30 then
    risk = { "pd-hall.maze-near" }
  else risk = { "pd-hall.maze-clear" } end
  if d.next_shift then risk = { "pd-hall.maze-status", risk, K.clock(d.next_shift - now) } end
  K.station(flow, risk)
end

function KIND.sleep(site, K)
  if not site.parent then return end
  local d = site.data
  -- A returning player must see the targeting beam and the shift warning.
  for _, b in ipairs(d.ballistas) do b.aim = nil end
  d.last, d.warned = nil, false
  -- A departed character is not an attack target on the next visit.
  if d.hunt then
    local unit = site.ents and site.ents.minotaur
    if unit and unit.valid then
      K.go(unit, unit.position, defines.distraction.none)
    end
    d.hunt, d.mode, d.next_roam = nil, "roam", 0
  end
end

function KIND.lever(site, key, player, entity, K)
  local q = tonumber(key:match("^lever%-(%d)$"))
  local d = site.data
  if d.levers[q] ~= false then return end
  d.levers[q] = true
  local pulled = 0
  for _, v in pairs(d.levers) do if v then pulled = pulled + 1 end end
  K.say(site, { "pd-legendary-labyrinth.lever", pulled, d.lever_total })
  -- the noise wakes the Minotaur
  local unit = site.ents and site.ents.minotaur
  if unit and unit.valid and player and player.character then
    d.hunt = { player = player.index, still = 0, lure_until = K.now(site) + 120 }
    if site.parent then player.print({ "pd-hall.maze-lever" }) end
    d.mode = "hunt"
    K.attack(unit, player.character, defines.distraction.none)
  end
  if pulled >= d.lever_total and not d.door_open then
    if site.parent then site.result = { "pd-hall.maze-switches", pulled } end
    open_door(site, K, { "pd-legendary-labyrinth.door" })
  end
end

function KIND.destroyed(site, tag, _, K)
  if tag == "minotaur" then
    site.data.minotaur_alive, site.data.hunt = false, nil
    if site.parent and not site.data.door_open then site.result = { "pd-hall.maze-slayer" } end
    K.feat(site, "labyrinth-theseus", nil)
    open_door(site, K, { "pd-legendary-labyrinth.minotaur-dead" })
  end
end

function KIND.step(site, p, K)
  if site.data.door_open and p.rx >= -7 and p.rx < 8 and p.ry >= -7 and p.ry < 8 then
    if K.get(site, "minotaur") then K.feat(site, "labyrinth-pacifist", p.player) end
    K.solve(site, p.player)
  end
end

return KIND
