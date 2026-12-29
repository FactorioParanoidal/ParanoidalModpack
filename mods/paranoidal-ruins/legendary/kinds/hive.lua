-- The Hive of the Queen: a colony grown around a monstrous brood mother. Six egg clutches feed her:
-- while any of them lives, the Queen heals almost as fast as she is hurt. The clutches hatch broods,
-- worms guard the approaches and the Queen spits acid. Kill the Queen and the whole hive dies.
local C = require("legendary.config")

local KIND = { name = "hive", tier = "citadel", size = 160, weight = 1, relic = "pd-relic-xeno-incubator", requires_enemy_bases = true }

local BROOD = { "medium-biter", "big-biter", "big-spitter", "medium-spitter" }

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  local soil = { "red-desert-2", "red-desert-3", "dirt-7", "red-desert-2" }
  plan:fill(function() return rng.pick(soil) end, -80, -80, 79, 79)
  for _ = 1, 30 do plan:disc("dirt-6", rng.next(-70, 70), rng.next(-70, 70), rng.next(3, 8), 0.8) end
  -- Construction takes multiple ticks. Only expose the queen to damage
  -- after the destruction listener is installed on the dormant site.
  local queen = plan:put("biter-spawner", -3, -3, { force = "legend", key = "queen", quality = C.boss_tier(16), invincible = true })
  if queen then d.queen_site = { queen.x, queen.y } end
  for i = 0, 5 do
    local a = i * math.pi / 3 + 0.3
    local x, y = math.floor(math.cos(a) * 22) - 2, math.floor(math.sin(a) * 22) - 2
    plan:put(i % 2 == 0 and "spitter-spawner" or "biter-spawner", x, y, { force = "legend", list = "egg", quality = C.boss_tier(8) })
  end
  for i = 0, 13 do
    local a = i * math.pi / 7 + rng.next() * 0.3
    local r = rng.next(34, 62)
    plan:put(r > 50 and "big-worm-turret" or "medium-worm-turret", math.floor(math.cos(a) * r) - 1, math.floor(math.sin(a) * r) - 1,
      { force = "legend", list = "worm", quality = C.boss_tier(5) })
  end
  for i = 0, 5 do
    local a = i * math.pi / 3 + 0.8
    local r = rng.next(52, 70)
    plan:put("biter-spawner", math.floor(math.cos(a) * r) - 3, math.floor(math.sin(a) * r) - 3, { force = "legend", list = "nest", quality = C.boss_tier(4) })
  end
  plan:vault(-2, 8)
  plan:vault(1, 8)
  -- decorations last: they take tiles
  plan:sprinkle({ "big-biter-corpse", "medium-spitter-corpse", "big-spitter-corpse", "medium-biter-corpse" }, 90)
end

function KIND.built(site, K)
  local d = site.data
  local queen = K.get(site, "queen")
  if not queen then
    local at = d.queen_site or { 0, 0 }
    queen = K.place(site, "biter-spawner", at[1], at[2], { force = "legend", key = "queen", quality = C.boss_tier(16) })
    if not queen then d.retry_queen = K.now(site) + 60; return end
  end
  d.retry_queen, d.queen_site = nil, nil
  K.watch(site, queen, "queen")
  queen.destructible = true
  rendering.draw_text({ text = { "pd-legendary-hive.queen" }, surface = site.surface, target = { entity = queen, offset = { 0, -3.5 } },
    color = { 0.8, 1, 0.3 }, scale = 1.6, alignment = "center" })
end

local function nearest(ctx, pos, radius)
  local best, bd
  for _, p in ipairs(ctx.players) do
    local dd = (p.pos.x - pos.x) ^ 2 + (p.pos.y - pos.y) ^ 2
    if dd < radius * radius and (not bd or dd < bd) then best, bd = p, dd end
  end
  return best
end

local function brood_list(site, K)
  local list, seen, n = K.list(site, "brood"), {}, 0
  for _, entity in ipairs(list) do
    local id = entity.unit_number
    if not seen[id] then n = n + 1; list[n], seen[id] = entity, true end
  end
  for i = #list, n + 1, -1 do list[i] = nil end
  site.lists = site.lists or {}
  site.lists.brood = list
  return list
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.retry_queen and ctx.tick >= d.retry_queen then KIND.built(site, K) end
  local queen = K.get(site, "queen")
  if not queen then return end
  local healing = ctx.tick % 60 < C.TICK_INTERVAL
  local hatching = ctx.tick >= (d.next_brood or 0)
  local eggs = (healing or hatching) and K.list(site, "egg")
  -- Use the same live list for the pulse, healing and the next brood.
  if healing and site.parent then
    if d.feeding and d.feeding > #eggs then
      K.float(site, queen.position, { "pd-hall.hive-cut", #eggs }, { 1, 0.8, 0.3 })
    end
    d.feeding = #eggs
  end
  if healing and #eggs > 0 then
    queen.health = math.min(queen.max_health, queen.health + queen.max_health * 0.015 * #eggs)
    for _, egg in ipairs(eggs) do
      K.line(site, egg.position, queen.position, { 0.5, 1, 0.3, 0.5 }, 50, 3)
    end
  end
  -- broods
  if hatching then
    d.next_brood = ctx.tick + K.ticks(15)
    local brood = brood_list(site, K)
    for _, egg in ipairs(eggs) do
      if #brood >= 40 then break end
      local target = nearest(ctx, egg.position, 70)
      if target then
        local before = #brood
        for _ = 1, math.min(2, 40 - #brood) do
          local unit = K.spawn(site, BROOD[math.random(#BROOD)], egg.position, C.boss_tier(2))
          if unit then
            K.attack(unit, target.char)
            brood[#brood + 1] = unit
          end
        end
        if site.parent and #brood > before then
          K.circle(site, egg.position, 4, { 1, 0.6, 0.2 }, 75, false)
          K.float(site, egg.position, { "pd-hall.hive-born", #brood - before }, { 1, 0.6, 0.2 })
        end
      end
    end
  end
  -- acid volleys of the Queen
  d.next_acid = d.next_acid or 0
  if ctx.tick >= d.next_acid then
    d.next_acid = ctx.tick + K.ticks(8)
    local pos = queen.position
    for _, p in ipairs(ctx.players) do
      if (p.pos.x - pos.x) ^ 2 + (p.pos.y - pos.y) ^ 2 < 40 * 40 then
        local at = { x = p.pos.x + math.random(-2, 2), y = p.pos.y + math.random(-2, 2) }
        K.circle(site, at, 3, { 0.6, 1, 0.2, 0.4 }, 60, true)
        d.acid = d.acid or {}
        d.acid[#d.acid + 1] = { at = ctx.tick + 60, pos = at }
      end
    end
  end
  if not d.acid then return end
  for i = #d.acid, 1, -1 do
    local a = d.acid[i]
    if ctx.tick >= a.at then
      table.remove(d.acid, i)
      K.effect(site, "acid-splash-fire-worm-big", a.pos)
      K.hurt(site, a.pos, 3, 70, "acid")
    end
  end
end

function KIND.hud(site, _, flow, K)
  local n = #K.list(site, "egg")
  if n == 0 then K.station(flow, { "pd-hall.hive-queen" }); return end
  K.station(flow, { "pd-hall.hive-pulse", n, K.clock((site.data.next_brood or 0) - K.now(site)) })
end

function KIND.sleep(site)
  -- The acid warning expires on world time even while the hall clock is paused.
  if site.parent then site.data.acid = nil end
end

function KIND.destroyed(site, tag, _, K)
  if tag ~= "queen" then return end
  -- Cleanup below kills every surviving clutch; it is not a player kill.
  if site.cargo and site.cargo.finds then site.data.brood_cut = #K.list(site, "egg") == 0 end
  for _, list in ipairs({ "egg", "worm", "nest", "brood" }) do
    for _, e in ipairs(list == "brood" and brood_list(site, K) or K.list(site, list)) do
      -- Death handlers may have removed other members since K.list took its snapshot.
      if e.valid then e.die() end
    end
  end
  K.say(site, { "pd-legendary-hive.dead" })
  K.solve(site, nil)
end

return KIND
