-- The "Red Director" works: a mad factory still arms its own defence. Each of the four sectors has
-- turrets fed by a cartridge workshop over a conveyor line; coal depots keep the workshops running.
-- While any sector is supplied, the Director's core is shielded and sends gun drones. Break the
-- workshops, cut the lines or burn the depots - when the last supply chain falls, the shield drops.
local C = require("legendary.config")

local KIND = { name = "director", tier = "citadel", size = 128, weight = 1, relic = "pd-relic-director-hive" }

local SECTORS = { { -40, -40 }, { 40, -40 }, { -40, 40 }, { 40, 40 } }

function KIND.layout(plan, site)
  local d = site.data
  plan:fill(function(x, y) return ((x + y) % 9 == 0) and "hazard-concrete-left" or "concrete" end, -64, -64, 63, 63)
  plan:fill("refined-concrete", -10, -10, 9, 9)
  plan:wall_ring(-62, -62, 61, 61, { { -1, 61 }, { 0, 61 }, { 1, 61 } })
  local core = plan:put("radar", -2, -2, { force = "legend", key = "core", quality = C.boss_tier(14), invincible = true })
  if core then d.core_pos = { core.x, core.y } end
  d.sectors = {}
  for k, s in ipairs(SECTORS) do
    local sx, sy = s[1], s[2]
    local sector = { x = sx, y = sy }
    -- four turrets in a square
    for _, o in ipairs({ { -6, -6 }, { 4, -6 }, { -6, 4 }, { 4, 4 } }) do
      plan:put("gun-turret", sx + o[1], sy + o[2], { force = "legend", quality = C.boss_tier(4), items = { ["firearm-magazine"] = 20 } })
    end
    -- the workshop between the sector and the core, the conveyor line from it to the turrets
    local fx, fy = math.floor(sx / 2) - 1, math.floor(sy / 2) - 1
    plan:put("burner-assembling-machine", fx, fy, { force = "legend", key = "fab-" .. k, recipe = "firearm-magazine",
      quality = C.boss_tier(6), items = { coal = 5, ["iron-plate"] = 40 } })
    -- horizontal run from the workshop to the sector column, then towards the turret square
    local hdir = sx < 0 and "west" or "east"
    local vdir = sy < 0 and "north" or "south"
    local y = fy + 1
    local x1 = sx < 0 and fx - 1 or fx + 3
    local hstep = sx < 0 and -1 or 1
    for x = x1, sx - hstep, hstep do
      plan:put("transport-belt", x, y, { force = "legend", dir = hdir, list = "belt-" .. k, quality = C.boss_tier(3) })
    end
    local vstep = sy < 0 and -1 or 1
    local y2 = sy < 0 and sy + 6 or sy - 7
    for yy = y, y2, vstep do
      plan:put("transport-belt", sx, yy, { force = "legend", dir = vdir, list = "belt-" .. k, quality = C.boss_tier(3) })
    end
    sector.length = math.abs(sx - x1) + math.abs(y2 - y) + 1
    d.sectors[k] = sector
  end
  -- coal depots: two on the axes
  for _, p in ipairs({ { -1, -30 }, { -1, 29 } }) do
    plan:put("iron-chest", p[1], p[2], { force = "legend", list = "depot", quality = C.boss_tier(8), items = { coal = 200 } })
  end
  -- crates and cover
  plan:scatter(C.WALL, 30, { force = "legend", invincible = true, locked = true }, { -56, -56, 55, 55 })
  plan:vault(-2, 5)
  plan:vault(1, 5)
end

function KIND.built(site, K)
  local d = site.data
  local core = K.get(site, "core")
  if not core then
    local pos = d.core_pos or { -0.5, -0.5 }
    core = K.place(site, "radar", pos[1], pos[2], { force = "legend", key = "core", quality = C.boss_tier(14), invincible = true })
    if not core then d.retry_core = true; return end
  end
  d.core_pos, d.retry_core = nil, nil
  K.watch(site, core, "core")
  d.shield = rendering.draw_circle({ surface = site.surface, target = core, radius = 4, color = { 1, 0.1, 0.1, 0.25 }, filled = true })
  rendering.draw_text({ text = { "pd-legendary-director.core" }, surface = site.surface, target = { entity = core, offset = { 0, -3 } },
    color = { 1, 0.3, 0.2 }, scale = 1.5, alignment = "center" })
end

local function workshop(site, K, k, sector)
  if sector.cut then return end
  local fab = K.get(site, "fab-" .. k)
  local belts = site.lists and site.lists["belt-" .. k]
  -- K.list compacts invalid links: inspect the original chain instead.
  -- Broken lines cannot be rebuilt in the sanctuary.
  if fab and belts and #belts > 0 and (not sector.length or #belts == sector.length) then
    for _, b in ipairs(belts) do
      if not b.valid then sector.cut = true; return end
    end
    return fab
  end
  sector.cut = true
end

local function refuel(fab, depots)
  if fab.get_item_count("coal") >= 2 then return end
  local fuel = { name = "coal", count = 1, quality = "normal" }
  for _, depot in ipairs(depots) do
    if depot.remove_item(fuel) == 1 then
      if fab.insert(fuel) == 0 then depot.insert(fuel) end
      return
    end
  end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  if d.shield_down or ctx.tick % 360 >= C.TICK_INTERVAL then return end
  if d.retry_core then KIND.built(site, K) end
  local core = K.get(site, "core")
  if not core then return end
  local surface = ctx.surface
  local alive = 0
  local depots = K.list(site, "depot")
  for k, s in ipairs(d.sectors) do
    local fab = #depots > 0 and workshop(site, K, k, s)
    if fab then
      alive = alive + 1
      refuel(fab, depots)
      if fab.get_item_count("iron-plate") < 20 then fab.insert({ name = "iron-plate", count = 20 }) end
      local area = { { site.x + s.x - 10, site.y + s.y - 10 }, { site.x + s.x + 10, site.y + s.y + 10 } }
      for _, t in pairs(surface.find_entities_filtered({ area = area, type = "ammo-turret", force = C.FORCE })) do
        if t.get_item_count("firearm-magazine") < 30 then t.insert({ name = "firearm-magazine", count = 2 }) end
      end
    end
  end
  if alive == 0 then
    d.shield_down = true
    core.destructible = true
    if d.shield and d.shield.valid then d.shield.destroy() end
    K.say(site, { "pd-legendary-director.shield" })
  elseif #ctx.players > 0 then
    -- gun drones
    local drones = K.list(site, "drone")
    if #drones < 6 then
      local drone = K.spawn(site, "bob-robot-gun-drone", core.position, C.boss_tier(3))
        or K.spawn(site, "medium-biter", core.position, C.boss_tier(3))
      if drone then
        site.lists = site.lists or {}
        site.lists.drone = site.lists.drone or {}
        table.insert(site.lists.drone, drone)
        site.lists.guardian = K.list(site, "guardian")
        table.insert(site.lists.guardian, drone)
        K.attack(drone, ctx.players[math.random(#ctx.players)].char)
      end
    end
  end
end

function KIND.destroyed(site, tag, _, K)
  if tag == "core" then
    K.say(site, { "pd-legendary-director.dead" })
    K.solve(site, nil)
  end
end

function KIND.solved(site, K)
  for k = 1, 4 do
    local fab = K.get(site, "fab-" .. k)
    if fab then fab.die() end
  end
  local surface = K.surface(site)
  for _, t in pairs(surface.find_entities_filtered({ area = K.area(site, 0), type = "ammo-turret", force = C.FORCE })) do t.die() end
end

return KIND
