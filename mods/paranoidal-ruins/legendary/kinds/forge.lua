-- The Forge of Hephaestus: the floor of the great hall breathes fire in a rhythm - stripes and
-- checkers glow orange, then burn. Cross it to the anvil. The anvil flashes the order of the three
-- bellows; work them in that order and the forge awakens. A wrong bellows spits fire.
local C = require("legendary.config")

local KIND = { name = "forge", tier = "trial", size = 96, weight = 1, relic = "pd-relic-hephaestus-forge" }

local CELL, HX0, HY0, NI, NJ = 4, -36, -28, 18, 14      -- hall: x -36..35, y -28..27
local PERIOD, WARN, COLD = 120, 50, 480
local function msg(key, ...) return { "pd-hall.forge-" .. key, ... } end
local STAMPS = { "A", "B", "C" }
local BELLOWS = { { -14, -37, { 1, 0.3, 0.2 }, "red" }, { -1, -40, { 0.3, 1, 0.3 }, "green" }, { 12, -37, { 0.3, 0.5, 1 }, "blue" } }

-- step -> list of hot cells as rectangles in cell units {i1, j1, i2, j2}
local function pattern(step)
  local out = {}
  local s = step % 8
  if s < 3 then
    for i = s, NI - 1, 3 do out[#out + 1] = { i, 0, i, NJ - 1 } end
  elseif s < 6 then
    for j = s - 3, NJ - 1, 3 do out[#out + 1] = { 0, j, NI - 1, j } end
  else
    for i = 0, NI - 1 do
      for j = 0, NJ - 1 do
        if (i + j) % 2 == s - 6 then out[#out + 1] = { i, j, i, j } end
      end
    end
  end
  return out
end

-- Shared immutable cell bounds; never store the render objects in this table.
local phases = {}
for phase = 0, 7 do phases[phase] = pattern(phase) end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill("red-desert-3", -48, -48, 47, 47)
  plan:fill(function(x, y) return ((math.floor((x - HX0) / CELL) + math.floor((y - HY0) / CELL)) % 2 == 0) and "black-refined-concrete" or "brown-refined-concrete" end,
    HX0, HY0, HX0 + NI * CELL - 1, HY0 + NJ * CELL - 1)
  plan:fill("refined-concrete", -40, -46, 39, -30)
  plan:wall_ring(-48, -48, 47, 47, { { -1, 47 }, { 0, 47 } })
  plan:wall_line(HX0 - 1, -47, HX0 - 1, 46)
  plan:wall_line(HX0 + NI * CELL, -47, HX0 + NI * CELL, 46)
  -- the anvil and the bellows
  plan:put("crash-site-spaceship-wreck-medium-1", -1, -36, { force = "neutral", invincible = true, locked = true, key = "anvil" })
  plan:vault(-6, -43)
  plan:vault(5, -43)
  d.order = rng.shuffle({ 1, 2, 3 })
  for i, b in ipairs(BELLOWS) do plan:lever("bellows-" .. i, b[1], b[2]) end
  -- sparks: scorch decorations on the hall floor
  plan:sprinkle({ "medium-scorchmark", "big-scorchmark" }, 24, nil, { HX0, HY0, HX0 + NI * CELL - 1, HY0 + NJ * CELL - 1 })
  d.input, d.misses = {}, 0
end

function KIND.built(site, K)
  for i, b in ipairs(BELLOWS) do
    K.circle(site, K.abs(site, b[1] + 0.5, b[2] + 0.5), 1.4, { b[3][1], b[3][2], b[3][3], 0.45 }, nil, true, true)
    K.text(site, K.abs(site, b[1]+0.5, b[2]-1.8), STAMPS[i], { 1, 1, 1 }, 1.8, nil, true)
  end
  K.ground_text(site, K.abs(site, 0, -31), { "pd-expedition.anvil" }, { 1, 0.72, 0.38 }, 1.3, true)
  K.light(site, K.abs(site, 0, -36), 3, { 1, 0.5, 0.2 }, true)
  K.text(site, K.abs(site, 0.5, 33), { "pd-legendary-forge.sign" }, { 1, 0.6, 0.3 }, 1.4, nil, true)
end

function KIND.pending(site) return site.data.striking ~= nil end

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.striking then
    local n = math.floor((ctx.tick - d.striking) / 60) + 1
    if n > 3 then
      K.say(site, { "pd-legendary-forge.awake" })
      K.solve(site, site.finisher and site.finisher.valid and site.finisher or nil)
    elseif n ~= d.struck then
      d.struck = n
      local b = BELLOWS[d.order[n]]
      K.line(site, K.abs(site, b[1]+0.5, b[2]+0.5), K.abs(site, 0, -35.5), b[3], 50, 8)
      K.effect(site, "spark-explosion", K.abs(site, 0, -35.5))
      K.text(site, K.abs(site, 0, -36), STAMPS[d.order[n]], b[3], 3, 54)
    end
    return
  end
  local heat = ctx.tick - (d.phase_offset or 0)
  local t = heat % PERIOD
  local phase = math.floor(heat / PERIOD) % 8
  local cold = site.parent and ctx.tick < COLD
  -- A harmless rehearsal of exactly the first hot pattern. The threshold
  -- stays on the hall clock; re-entering never grants a second grace period.
  local rehearsal = cold and ctx.tick >= COLD - PERIOD
  if (not cold or rehearsal) and (t < C.TICK_INTERVAL or (t >= WARN and t < WARN + C.TICK_INTERVAL)) then
    local color = rehearsal and { 0.3, 0.8, 1, 0.42 } or t < WARN and { 0.9, 0.5, 0.1, 0.35 } or { 1, 0.15, 0.05, 0.55 }
    local ttl = t < WARN and WARN or PERIOD - WARN
    for _, r in ipairs(phases[rehearsal and COLD / PERIOD or phase]) do
      K.keep(site, rendering.draw_rectangle({ surface = site.surface, filled = true, draw_on_ground = true, color = color,
        left_top = K.abs(site, HX0 + r[1] * CELL, HY0 + r[2] * CELL),
        right_bottom = K.abs(site, HX0 + (r[3] + 1) * CELL, HY0 + (r[4] + 1) * CELL), time_to_live = ttl }), site.training)
    end
  end
  if not cold and t >= WARN then
    for _, p in ipairs(ctx.players) do
      local i, j = math.floor((p.rx - HX0) / CELL), math.floor((p.ry - HY0) / CELL)
      if i >= 0 and j >= 0 and i < NI and j < NJ then
        if (phase < 3 and i % 3 == phase) or (phase >= 3 and phase < 6 and j % 3 == phase - 3)
            or (phase >= 6 and (i + j) % 2 == phase - 6) then
          K.damage(p.char, 14, "fire")
          K.stick(site, p.char, "fire-sticker")
        end
      end
    end
  end
  -- the anvil shows the order of the bellows, one second per bellows, every eight seconds
  local s = ctx.tick % 480
  if s < 6 or (s >= 60 and s < 66) or (s >= 120 and s < 126) then
    local n = s < 6 and 1 or (s < 66 and 2 or 3)
    local b = BELLOWS[d.order[n]]
    K.circle(site, K.abs(site, 0, -35.5), 2.2, { b[3][1], b[3][2], b[3][3], 0.6 }, 50, true)
    K.text(site, K.abs(site, 0, -35.5), n .. "/3   " .. STAMPS[d.order[n]], { 1, 1, 1 }, 1.9, 55)
    if cold then K.text(site, K.abs(site, 0, 37), n .. "/3   " .. STAMPS[d.order[n]], b[3], 2.2, 55) end
  end
end

function KIND.sleep(site)
  if not site.parent or site.clock < COLD then return end
  -- Re-announce the interrupted pattern. The old warning expires on world
  -- time; neither a fresh eight-second grace period nor invisible heat is fair.
  local d = site.data
  local phase = math.floor((site.clock - (d.phase_offset or 0)) / PERIOD) % 8
  d.phase_offset = site.clock - phase * PERIOD
end

function KIND.lever(site, key, player, entity, K)
  local i = tonumber(key:match("^bellows%-(%d)$"))
  local d = site.data
  if not BELLOWS[i] or d.striking then return end
  local b = BELLOWS[i]
  K.relever(site, key, b[1] + 0.5, b[2] + 0.5)
  d.input[#d.input + 1] = i
  local n = #d.input
  if d.order[n] ~= i then
    d.input = {}
    if d.misses then d.misses = d.misses + 1 end
    K.say(site, site.parent and msg("miss", n, STAMPS[i], STAMPS[d.order[n]]) or { "pd-legendary-forge.wrong" })
    if site.training then return end
    for _ = 1, 6 do K.flame(site, K.abs(site, b[1] + math.random(-3, 3), b[2] + math.random(1, 4))) end
    K.explode(site, K.abs(site, b[1] + 0.5, b[2] + 2), 3, 60, "big-explosion")
    return
  end
  K.float(site, entity and entity.valid and entity.position or K.abs(site, b[1], b[2]), { "pd-legendary-forge.bellows", n, 3 }, { 1, 0.7, 0.3 })
  if n == 3 then
    if site.parent and player then
      d.striking, d.smith = K.now(site), player.index
      K.commit_finish(site, player)
    else
      K.say(site, { "pd-legendary-forge.awake" })
      K.solve(site, player)
    end
  end
end

function KIND.hud(site, _, flow, K)
  local marks = {}
  for i, index in ipairs(site.data.input) do marks[i] = STAMPS[index] end
  for i = #marks+1, 3 do marks[i] = "_" end
  local d, now = site.data, K.now(site)
  local status = { "pd-expedition.stamps", table.concat(marks, "  ") }
  if d.striking then
    status = msg("strike", d.struck or 0, table.concat(marks, "  "))
  else
    if now < COLD then status = msg("safe", K.clock(COLD - now)) end
    local sequence = math.floor((now % 480) / 60) + 1
    if sequence <= 3 then status = msg("show", sequence, STAMPS[d.order[sequence]], status) end
  end
  K.station(flow, status)
end

return KIND
