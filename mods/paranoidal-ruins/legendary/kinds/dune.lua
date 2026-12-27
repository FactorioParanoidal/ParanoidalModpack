-- The Dune: a sea of sand around a rock sietch. Every step makes the sand tremble: the vibration
-- meter grows while you move (three times faster in a vehicle), and falls while you stand still.
-- When it is full, the ground rumbles and Shai-Hulud bursts out where you stood. Thumpers draw the
-- worm away for half a minute. In the heart of the sietch lie the reward and, once it is taken,
-- an endless vein of ore.
local C = require("legendary.config")

local KIND = { name = "dune", tier = "trial", size = 160, weight = 1, relic = "pd-relic-deep-drill" }

local SIETCH = 12
local THUMPERS = { { -50, 40 }, { 45, 45 }, { -55, -35 }, { 50, -40 }, { 0, 60 } }
local VEIN = { "infinite-angels-ore1", "infinite-angels-ore3", "infinite-angels-ore5", "infinite-angels-ore6", "infinite-coal" }

local function scatter(plan)
  plan:scatter({ "big-sand-rock", "big-sand-rock", "huge-rock" }, 70, { force = "neutral" }, { -78, -78, 77, 77 })
end

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  local sand = { "sand-1", "sand-2", "sand-3", "sand-2" }
  plan:fill(function() return rng.pick(sand) end, -80, -80, 79, 79)
  for _ = 1, 26 do plan:disc("red-desert-1", rng.next(-70, 70), rng.next(-70, 70), rng.next(3, 9), 0.7) end
  if not site.parent then scatter(plan) end
  -- the sietch: a ring of huge rocks with one gap, a stone floor and the reward
  plan:disc("rough-stone-path", 0, 0, SIETCH + 2)
  for i = 0, 35 do
    local a = i * math.pi / 18
    if not (a > 1.2 and a < 1.9) then
      plan:put("huge-rock", math.floor(math.cos(a) * SIETCH) - 1, math.floor(math.sin(a) * SIETCH) - 1,
        { force = "neutral", invincible = true, locked = true })
    end
  end
  plan:fill("lab-dark-1", -3, -3, 2, 2)
  plan:vault(-2, -1)
  plan:vault(1, -1)
  d.thumpers = {}
  for i, t in ipairs(THUMPERS) do
    plan:lever("thumper-" .. i, t[1], t[2])
    d.thumpers[i] = { x = t[1] + 0.5, y = t[2] + 0.5, used = false }
  end
  if site.parent then
    plan:reserve(-9, -7, 8, 8)
    plan:reserve(-2, 9, 1, 16)
    scatter(plan)
  end
  -- decorations last: they take tiles
  plan:sprinkle({ "big-biter-corpse", "medium-biter-corpse", "behemoth-biter-corpse" }, 60)
  d.meter = {}
end

function KIND.built(site, K)
  K.text(site, K.abs(site, 0, 79), { "pd-legendary-dune.sign" }, { 1, 0.85, 0.5 }, 1.6, nil, true)
end

local function bar(v)
  local n = math.floor(v / 10 + 0.5)
  return string.rep("|", n) .. string.rep(".", 10 - n)
end

local function strike(site, ctx, K, pos)
  K.explode(site, pos, 4.5, 170, "big-explosion")
  for _ = 1, 6 do
    K.effect(site, "explosion-hit", { x = pos.x + math.random(-3, 3), y = pos.y + math.random(-3, 3) })
  end
  local worm = K.spawn(site, "big-worm-turret", pos, C.boss_tier(6))
  if worm then
    worm.destructible = false
    site.data.worms = site.data.worms or {}
    table.insert(site.data.worms, { entity = worm, until_tick = ctx.tick + K.ticks(4) })
  end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  d.last = d.last or {}
  -- worms sink back into the sand
  for i = #(d.worms or {}), 1, -1 do
    local w = d.worms[i]
    if not w.entity.valid or ctx.tick >= w.until_tick then
      if w.entity.valid then w.entity.destroy() end
      table.remove(d.worms, i)
    end
  end
  -- pending strikes
  for i = #(d.strikes or {}), 1, -1 do
    local s = d.strikes[i]
    if ctx.tick >= s.at then
      table.remove(d.strikes, i)
      strike(site, ctx, K, s.pos)
    end
  end
  local lure = d.lure_until and ctx.tick < d.lure_until
  for _, p in ipairs(ctx.players) do
    local id = p.player.index
    local last = d.last[id]
    local moved = last and last.tick == ctx.tick - C.TICK_INTERVAL
      and math.sqrt((p.pos.x - last.x) ^ 2 + (p.pos.y - last.y) ^ 2) or 0
    last = last or {}
    last.x, last.y, last.tick = p.pos.x, p.pos.y, ctx.tick
    d.last[id] = last
    local in_sand = p.inside and (p.rx * p.rx + p.ry * p.ry) > (SIETCH + 1) ^ 2
    local m = d.meter[id] or 0
    if in_sand and not lure and p.char.valid then
      local gain = -4
      if moved >= 0.05 then
        gain = moved * (p.vehicle and 4.5 or 1.5)
        local shooting = p.char.shooting_state
        if shooting and shooting.state ~= defines.shooting.not_shooting then gain = gain + 2 end
      end
      m = math.max(0, math.min(100, m + gain))
    else
      m = math.max(0, m - 6)
    end
    if m >= 100 then
      m = 35
      p.player.print({ "pd-legendary-dune.rumble" }, { color = { 1, 0.6, 0.2 } })
      K.feat(site, "dune-dinner", p.player)
      K.circle(site, p.pos, 4.5, { 0.9, 0.6, 0.2, 0.35 }, 75, true)
      d.strikes = d.strikes or {}
      table.insert(d.strikes, { at = ctx.tick + 75, pos = { x = p.pos.x, y = p.pos.y } })
    end
    d.meter[id] = m
    if in_sand and p.char.valid then
      local color = m > 75 and { 1, 0.3, 0.2 } or (m > 45 and { 1, 0.8, 0.3 } or { 0.8, 0.9, 1 })
      rendering.draw_text({ text = { "pd-legendary-dune.meter", bar(m) }, surface = site.surface,
        target = { entity = p.char, offset = { 0, -2.6 } }, color = color, scale = 1.1, alignment = "center",
        time_to_live = 7, players = { p.player } })
    end
  end
end

function KIND.lever(site, key, player, entity, K)
  local i = tonumber(key:match("^thumper%-(%d)$"))
  local d = site.data
  local t = i and d.thumpers[i]
  if not t or t.used then return end
  t.used = true
  d.lure_until = K.now(site) + K.ticks(30)
  K.say(site, { "pd-legendary-dune.thumper", math.floor(K.ticks(30) / 60) })
  -- put_near may have moved the switch. The bait circle must miss the
  -- actual control; existing red circles remain dangerous during the lure.
  local pos = { x = entity.position.x, y = entity.position.y + 6 }
  d.strikes = d.strikes or {}
  table.insert(d.strikes, { at = K.now(site) + 120, pos = pos })
  K.circle(site, pos, 4.5, { 0.9, 0.6, 0.2, 0.35 }, 120, true)
end

function KIND.hud(site, player, flow, K)
  local d, now = site.data, K.now(site)
  local meter = math.floor(d.meter[player.index] or 0)
  if d.lure_until and now < d.lure_until then
    K.station(flow, { "pd-hall.dune-lure", K.clock(d.lure_until - now), meter })
  else K.station(flow, { "pd-hall.dune-meter", meter }) end
end

-- A 9x9 drill must not have to accept two different acids. Keep the two
-- ore pairs on opposite sides, with the dry coal seam by the southern gap.
local PATCHES = {
  { x = -9, y = -7, w = 7, h = 8, names = { VEIN[1], VEIN[2] } },
  { x = 2, y = -7, w = 7, h = 8, names = { VEIN[3], VEIN[4] } },
  { x = -2, y = 5, w = 4, h = 4, names = { VEIN[5] } },
}

local function seams(site, surface)
  local total = 0
  site.data.seams = {}
  for i, patch in ipairs(PATCHES) do
    local names, fluid = {}, nil
    for _, name in ipairs(patch.names) do
      local proto = prototypes.entity[name]
      if proto and proto.type == "resource" and proto.infinite_resource then
        local needs = proto.mineable_properties.required_fluid
        if #names == 0 or needs == fluid then names[#names+1], fluid = name, needs end
      end
    end
    local placed = 0
    if #names > 0 then
      for n = 0, patch.w * patch.h - 1 do
        local x, y = patch.x + n % patch.w, patch.y + math.floor(n / patch.w)
        local ore = surface.create_entity({ name = names[n % #names + 1], amount = 600000,
          position = { site.x + x + 0.5, site.y + y + 0.5 }, enable_tree_removal = false, snap_to_tile_center = true })
        if ore and ore.valid then placed = placed + 1 end
      end
    end
    if placed > 0 then
      site.data.seams[i] = { fluid = fluid, count = placed }
      total = total + placed
    end
  end
  if total == 0 then site.result = { "pd-hall.dune-none" }; return end
  local receipt = { "", { "pd-hall.dune-freight", total } }
  for i = 1, #PATCHES do
    local seam = site.data.seams[i]
    if seam then
      local fluid = seam.fluid and prototypes.fluid[seam.fluid]
      local need = fluid and fluid.localised_name or seam.fluid or { "pd-hall.dune-dry" }
      receipt[#receipt+1] = { "pd-hall.dune-bed-" .. i, seam.count, need }
    end
  end
  site.result = receipt
end

function KIND.step(site, p, K)
  if p.rx > -3 and p.rx < 3 and p.ry > -3 and p.ry < 3 then
    if site.parent and not site.data.seams then
      local surface = K.surface(site)
      if not surface then return end
      seams(site, surface)
    end
    K.solve(site, p.player)
  end
end

function KIND.sleep(site)
  if not site.parent then return end
  -- A visual warning has a world TTL. Don't resume an invisible eruption.
  local d = site.data
  d.strikes, d.last, d.meter = nil, {}, {}
  for _, row in ipairs(d.worms or {}) do if row.entity.valid then row.entity.destroy() end end
  d.worms = nil
end

-- After the victory the sietch floor becomes an endless vein; the sanctuary rules are gone, so an
-- outpost can be built around it.
function KIND.solved(site, K)
  local d = site.data
  for _, row in ipairs(d.worms or {}) do if row.entity.valid then row.entity.destroy() end end
  d.worms, d.strikes = nil, nil
  local surface = K.surface(site)
  if not surface then return end
  if site.parent then
    if not d.seams then seams(site, surface) end
    for i, patch in ipairs(PATCHES) do
      local seam = d.seams[i]
      if seam then
        local fluid = seam.fluid and prototypes.fluid[seam.fluid]
        local need = fluid and fluid.localised_name or seam.fluid or { "pd-hall.dune-dry" }
        K.text(site, K.abs(site, patch.x + patch.w / 2, patch.y - 0.8), need, { 1, 0.85, 0.4 }, 0.9, nil, true)
      end
    end
    K.say(site, site.result)
    return
  end
  local k = 0
  for x = -8, 7 do
    for y = 4, 11 do
      k = k + 1
      local name = VEIN[(k % #VEIN) + 1]
      if prototypes.entity[name] then
        surface.create_entity({ name = name, position = { site.x + x + 0.5, site.y + y + 0.5 }, amount = 600000,
          enable_tree_removal = false, snap_to_tile_center = true })
      end
    end
  end
  K.say(site, { "pd-legendary-dune.vein" })
end

return KIND
