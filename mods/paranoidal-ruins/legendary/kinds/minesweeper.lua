-- The Sapper's Field: literally minesweeper. Every stepped-on cell shows the number of mines among
-- its eight neighbours; a zero opens its neighbours. A mine explodes under the careless. Reach the
-- far row in a world site. In a new hall, uncover a connected safe trail and cross the field;
-- the magnetometer can progressively reveal a route even when the numbers are ambiguous.
local C = require("legendary.config")

local KIND = { name = "minesweeper", tier = "trial", size = 96, weight = 1, relic = "pd-relic-minelayer" }

local N, CELL, F0 = 20, 4, -40     -- 20 x 20 cells of 4 x 4 tiles, field from -40 to 39
local MINES = 66
local COLORS = {
  { 0.3, 0.5, 1 }, { 0.3, 0.9, 0.3 }, { 1, 0.3, 0.3 }, { 0.5, 0.3, 1 },
  { 0.8, 0.3, 0.1 }, { 0.2, 0.9, 0.9 }, { 1, 1, 1 }, { 0.7, 0.7, 0.7 },
}

local function idx(i, j) return j * N + i end
local function msg(key, ...) return { "pd-hall.mine-" .. key, ... } end

function KIND.brief(room)
  local old = room and room.data and not room.data.trail and room.state ~= "waiting"
  return { old and "pd-expedition-goal.minesweeper" or "pd-expedition-goal.mine-trail" }
end

-- Grid topology is common to all fields. Preserve the old di/dj order and
-- use the same zero-based keys as the saved mine and reveal maps.
local neighbors = {}
local function around(k)
  if neighbors[k] then return neighbors[k] end
  local i, j = k % N, math.floor(k / N)
  local out = {}
  for a = math.max(0, i - 1), math.min(N - 1, i + 1) do
    for b = math.max(0, j - 1), math.min(N - 1, j + 1) do
      if a ~= i or b ~= j then out[#out + 1] = idx(a, b) end
    end
  end
  neighbors[k] = out
  return out
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill("concrete", -48, -48, 47, 47)
  plan:fill("stone-path", F0, F0, F0 + N * CELL - 1, F0 + N * CELL - 1)
  for i = 0, N - 1 do
    for j = 0, N - 1 do
      if (i + j) % 2 == 0 then plan:fill("rough-stone-path", F0 + CELL * i, F0 + CELL * j, F0 + CELL * i + 3, F0 + CELL * j + 3) end
    end
  end
  plan:fill("hazard-concrete-left", F0, 40, F0 + N * CELL - 1, 40)
  plan:wall_ring(-48, -48, 47, 47, { { -1, 47 }, { 0, 47 }, { 1, 47 } })
  plan:wall_line(F0 - 1, -47, F0 - 1, 46)
  plan:wall_line(F0 + N * CELL, -47, F0 + N * CELL, 46)
  -- the cache room behind a gate in the north
  for x = F0, F0 + N * CELL - 1 do
    if x >= -2 and x <= 1 then
      plan:put(C.WALL, x, -41, { force = "legend", invincible = true, locked = true, list = "gate" })
    else
      plan:wall(x, -41)
    end
  end
  plan:fill("refined-concrete", F0, -47, F0 + N * CELL - 1, -42)
  plan:vault(-2, -45)
  plan:vault(1, -45)
  plan:lever("magnetometer", 6, 43)
  -- mines: none in the bottom row, which starts revealed
  d.mines, d.revealed, d.boom = {}, {}, {}
  -- New halls always have at least one walkable four-connected route. It is
  -- not an answer key: the player may uncover any safe path to either door.
  local reserved = {}
  if site.parent then
    d.trail, d.crossing = true, {}
    local i = N/2
    for j = 0, N-2 do
      reserved[idx(i, j)] = true
      local next_i = math.max(0, math.min(N-1, i + rng.next(-1, 1)))
      reserved[idx(next_i, j)] = true
      i = next_i
    end
  end
  local placed = 0
  while placed < MINES do
    local i, j = rng.next(0, N - 1), rng.next(0, N - 2)
    if not reserved[idx(i, j)] and not d.mines[idx(i, j)] then
      d.mines[idx(i, j)] = true
      placed = placed + 1
    end
  end
end

local function cell_center(site, i, j)
  return { x = site.x + F0 + CELL * i + 2, y = site.y + F0 + CELL * j + 2 }
end

local function reveal(site, start, tiles, out)
  local d = site.data
  if d.revealed[start] or d.mines[start] then return end
  local queue, head = { start }, 1
  d.revealed[start] = true
  while head <= #queue do
    local k = queue[head]
    head = head + 1
    local i, j = k % N, math.floor(k / N)
    local adjacent, n = around(k), 0
    for _, nb in ipairs(adjacent) do if d.mines[nb] then n = n + 1 end end
    if n > 0 then
      out[#out + 1] = { i, j, n }
    else
      -- No neighboring mines: mark on enqueue so each cell enters once.
      for _, nb in ipairs(adjacent) do
        if not d.revealed[nb] then
          d.revealed[nb] = true
          queue[#queue + 1] = nb
        end
      end
    end
    local x0, y0 = site.x + F0 + CELL * i, site.y + F0 + CELL * j
    for x = 0, CELL - 1 do
      for y = 0, CELL - 1 do
        tiles[#tiles + 1] = { name = "refined-concrete", position = { x0 + x, y0 + y } }
      end
    end
  end
end

local function open(site, K, list)
  local tiles, out = {}, {}
  for _, k in ipairs(list) do reveal(site, k, tiles, out) end
  if site.training then
    -- One projected plate per revealed cell. Never repaint a player's
    -- post-victory paving (or reveal the first route in the new attempt).
    for i = 1, #tiles, CELL*CELL do
      local a = tiles[i].position
      K.keep(site, rendering.draw_rectangle{surface=site.surface, left_top=a,
        right_bottom={a[1]+CELL,a[2]+CELL}, filled=true, draw_on_ground=true, color={0.28,0.34,0.43}}, true)
    end
  elseif #tiles > 0 then K.surface(site).set_tiles(tiles, true, false, true, false) end
  for _, c in ipairs(out) do
    K.ground_text(site, cell_center(site, c[1], c[2]), tostring(c[3]), COLORS[c[3]], 3, true)
  end
end

function KIND.built(site, K)
  if site.training then
    K.keep(site, rendering.draw_rectangle{surface=site.surface, left_top={F0,F0}, right_bottom={-F0,-F0},
      filled=true, draw_on_ground=true, color={0.06,0.09,0.14}}, true)
    for i = F0, -F0, CELL do
      K.keep(site,K.line(site,{i,F0},{i,-F0},{0.6,0.7,0.8},nil,1),true)
      K.keep(site,K.line(site,{F0,i},{-F0,i},{0.6,0.7,0.8},nil,1),true)
    end
  end
  local row = {}
  for i = 0, N - 1 do row[#row + 1] = idx(i, N - 1) end
  open(site, K, row)
  K.text(site, K.abs(site, 0, 44), { "pd-legendary-minesweeper.sign" }, { 1, 0.9, 0.4 }, 1.4, nil, true)
end

local function cell_at(rx, ry)
  local i, j = math.floor((rx - F0) / CELL), math.floor((ry - F0) / CELL)
  if i < 0 or j < 0 or i >= N or j >= N then return nil end
  return i, j
end

-- A route search is bounded by the 400 cells and runs only on a scan or
-- a new reveal, never in the tick handler. A blasted X is still a mine.
local function route(d, revealed_only)
  local queue, prev = {}, {}
  for i = 0, N-1 do
    local start = idx(i, N-1)
    queue[#queue+1], prev[start] = start, false
  end
  local head = 1
  while head <= #queue do
    local k = queue[head]
    head = head + 1
    if k == N/2 or k == N/2-1 then
      local path = {}
      while k do path[#path+1], k = k, prev[k] end
      return path
    end
    for _, nb in ipairs(around(k)) do
      if (nb % N == k % N or math.floor(nb / N) == math.floor(k / N)) and prev[nb] == nil
        and not d.mines[nb] and (not revealed_only or d.revealed[nb]) then
        prev[nb], queue[#queue+1] = k, nb
      end
    end
  end
end

local function guide(site, K, path)
  local last
  for _, k in ipairs(path) do
    local at = cell_center(site, k % N, math.floor(k / N))
    if last then K.keep(site, K.line(site, last, at, {0.25, 1, 0.6}, nil, 4, 0.7), true) end
    last = at
  end
end

local function mark_path(site, K)
  local d = site.data
  if d.connected or not (d.revealed[N/2] or d.revealed[N/2-1]) then return end
  local path = route(d, true)
  if path then d.connected = true; guide(site, K, path) end
end

-- The map is shared, but a person entering the cache must have crossed the
-- field from the south. Stepping round the edge or teleporting straight into
-- the cache after a partner opened the gate is not a crossing.
function KIND.step(site, p, K)
  local d, id = site.data, p.player.index
  if p.ry < -41 then
    if d.crossing and d.crossing[id] ~= -1 then return end
    if d.gate_open and p.ry >= -47 and p.rx >= F0 and p.rx < F0 + N * CELL then
      if not next(d.boom) then K.feat(site, "minesweeper-flawless", p.player) end
      if site.parent and d.trail then
        local hits = 0
        for _ in pairs(d.boom) do hits = hits + 1 end
        site.result = msg("result", hits)
      end
      K.solve(site, p.player)
    end
    return
  end
  local i, j = cell_at(p.rx, p.ry)
  if not i then
    if d.crossing and (p.ry >= F0 or p.rx < -2 or p.rx >= 2) then d.crossing[id] = nil end
    return
  end
  local k = idx(i, j)
  if d.crossing then
    local last = d.crossing[id]
    local near = last and last >= 0 and math.abs(i - last % N) <= 1 and math.abs(j - math.floor(last / N)) <= 1
    d.crossing[id] = (j == N-1 or near or last == -1 and j == 0) and k or nil
  end
  if d.mines[k] and not d.boom[k] then
    d.boom[k] = true
    d.revealed[k] = true
    local pos = cell_center(site, i, j)
    if not site.training then
      K.explode(site, p.pos, 3.5, 160, "big-explosion")
      K.effect(site, "medium-scorchmark", pos)
    end
    K.ground_text(site, pos, "X", { 1, 0.1, 0.1 }, 3, true)
    if not site.training then p.player.print({ "pd-legendary-minesweeper.boom" }, { color = { 1, 0.3, 0.2 } }) end
  elseif not d.revealed[k] then
    open(site, K, { k })
    if d.trail then mark_path(site, K); d.checked = true end
  end
  if d.trail then
    if not d.checked then mark_path(site, K); d.checked = true end
    if not d.connected or d.mines[k] or j ~= 0 or (i ~= N/2 and i ~= N/2-1) then return end
    if d.crossing then
      if not d.crossing[id] then return end
      d.crossing[id] = -1
    end
  end
  if j == 0 and not d.gate_open then
    d.gate_open = true
    K.destroy_list(site, "gate")
    if not site.training then
      K.say(site, { "pd-legendary-minesweeper.gate" })
      K.sound(site, "utility/game_won", K.abs(site, 0, -41))
    end
  end
end

function KIND.lever(site, key, player, entity, K)
  if key ~= "magnetometer" then return end
  local d = site.data
  if d.trail then
    -- Reading the instrument is the deterministic alternative to guessing.
    -- Reveal three more cells *with their numbers*, not a transient hint.
    if d.magnet_ready then return end
    local path, shown = route(d, false), 0
    if path then
      for n = #path, 1, -1 do
        local k = path[n]
        if not d.revealed[k] and shown < 3 then
          open(site, K, { k })
          K.circle(site, cell_center(site, k % N, math.floor(k/N)), 1.6, {0.2, 1, 0.3, 0.45}, 60*40, true)
          shown = shown + 1
        end
      end
    end
    mark_path(site, K)
    d.magnet_ready = K.now(site) + K.ticks(120)
    K.say(site, msg("scan", shown, K.clock(K.ticks(120))))
    return
  end
  -- three hidden safe cells next to the revealed area
  local frontier = {}
  for i = 0, N - 1 do
    for j = 0, N - 1 do
      local k = idx(i, j)
      if not d.revealed[k] and not d.mines[k] then
        for _, nb in ipairs(around(k)) do
          if d.revealed[nb] then frontier[#frontier + 1] = k break end
        end
      end
    end
  end
  local shown = 0
  while shown < 3 and #frontier > 0 do
    local pick = table.remove(frontier, math.random(#frontier))
    K.circle(site, cell_center(site, pick % N, math.floor(pick / N)), 1.6, { 0.2, 1, 0.3, 0.45 }, 60 * 40, true)
    shown = shown + 1
  end
  K.say(site, { "pd-legendary-minesweeper.magnet", shown })
  d.magnet_ready = K.now(site) + K.ticks(120)
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  local crossing = d.crossing and d.crossing[player.index]
  if d.connected and d.crossing and crossing ~= -1 then
    K.station(flow, msg(crossing and "trail" or "cross"), nil, nil, msg("logic"))
  elseif d.gate_open then K.station(flow, msg("open"))
  elseif not d.trail then K.station(flow, { "pd-legendary-minesweeper.sign" })
  elseif d.connected then K.station(flow, msg("trail"))
  else
    local wait = d.magnet_ready and K.clock(d.magnet_ready - K.now(site)) or msg("ready")
    K.station(flow, msg("goal", wait), nil, nil, msg("logic"))
  end
end

function KIND.sleep(site)
  if site.data.crossing then site.data.crossing = {} end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.magnet_ready and ctx.tick >= d.magnet_ready and not K.get(site, "magnetometer") then
    K.relever(site, "magnetometer", 6.5, 43.5)
    d.magnet_ready = nil
  end
end

return KIND
