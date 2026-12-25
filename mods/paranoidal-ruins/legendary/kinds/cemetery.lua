-- The Cemetery of the First Colonists: rows of graves around the founder's crypt. Every grave is a
-- lottery - good gear of high quality, nothing, or the restless dead. Each dug grave raises the
-- wrath of the cemetery; at twenty a swarm of the dead rises and the graves close. The Founder sleeps
-- in the crypt: dig his grave and defeat him for the cemetery's own relic.
local C = require("legendary.config")
local loot = require("legendary.loot")

local KIND = { name = "cemetery", tier = "citadel", size = 128, weight = 1, relic = "pd-relic-funeral-bell",
  requires_enemy_bases = true, fauna_free_guardian = "bm_fake_human_melee_8" }

local WRATH_MAX = 20
local DEAD = { "bm_fake_human_melee_3", "bm_fake_human_melee_4", "bm_fake_human_pistol_gunner_3" }

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  local soil = { "grass-3", "grass-4", "dirt-4", "grass-3" }
  plan:fill(function() return rng.pick(soil) end, -64, -64, 63, 63)
  plan:wall_ring(-62, -62, 61, 61, { { -1, 61 }, { 0, 61 }, { 1, 61 } })
  plan:fill("stone-path", -2, -60, 1, 60)
  plan:fill("stone-path", -60, -2, 59, 1)
  -- the founder's crypt
  plan:fill("lab-dark-1", -9, -9, 8, 8)
  plan:wall_ring(-10, -10, 9, 9, { { -1, 9 }, { 0, 9 }, { 1, 9 } })
  plan:lever("founder", -1, -4)
  plan:vault(-6, -7)
  plan:vault(5, -7)
  -- graves in four fields
  d.graves = {}
  for _, field in ipairs({ { -56, -56 }, { 8, -56 }, { -56, 8 }, { 8, 8 } }) do
    for row = 0, 5 do
      for col = 0, 5 do
        local gx, gy = field[1] + col * 8 + 2, field[2] + row * 8 + 2
        local r = rng.next()
        local fate = r < 0.4 and "treasure" or (r < 0.6 and "empty" or "dead")
        plan:fill("dirt-6", gx - 1, gy + 1, gx + 1, gy + 3)
        local index = #d.graves + 1
        if plan:lever("grave-" .. index, gx, gy) then
          if site.parent then plan:reserve(gx - 1, gy + 1, gx + 1, gy + 3) end
          d.graves[index] = { x = gx, y = gy, fate = fate }
        end
      end
    end
  end
  plan:sprinkle({ "dead-grey-trunk", "dead-tree-desert", "dry-tree" }, 40, { force = "neutral" })
  d.wrath = 0
  if site.parent then d.finds = 0 end
end

function KIND.built(site, K)
  K.text(site, K.abs(site, 0.5, 58), { "pd-legendary-cemetery.sign" }, { 0.8, 0.8, 0.9 }, 1.5, nil, true)
  K.light(site, K.abs(site, 0, -4), 2, { 0.5, 0.6, 1 }, true)
  if site.parent then
    K.text(site, K.abs(site, 0, 12), { "pd-hall.grave-stop-sign" }, { 0.6, 0.9, 1 }, 1, nil, true)
    K.text(site, K.abs(site, -0.5, -5.5), { "pd-hall.grave-wake" }, { 1, 0.5, 0.4 }, 1, nil, true)
  end
end

local function seal(site, K)
  local d = site.data
  for n, grave in ipairs(d.graves) do
    local lever = K.get(site, "grave-" .. n)
    if lever then lever.minable_flag = false end
    grave.dug = true
  end
end

-- A voluntary stop is not a victory. The party keeps only what it physically
-- recovered. The separate crypt is still available for an explicit boss fight.
local function can_stop(site, player, K)
  local d = site.data
  return site.parent and site.state == "dormant" and d.wrath > 0 and not (d.swarm or d.stopped or d.founder)
    and K.dist(player.physical_position, K.abs(site, 0, 12)) <= 4
end

function KIND.action(site, player, action, K)
  if action ~= "stop-dig" or not can_stop(site, player, K) then return end
  site.data.stopped = true
  seal(site, K)
  K.say(site, { "pd-hall.grave-stopped" })
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  if d.founder then K.station(flow, { "pd-hall.grave-fight" }); return end
  if d.swarm then K.station(flow, { "pd-hall.grave-retry" }); return end
  if d.stopped then K.station(flow, { "pd-hall.grave-stopped" }); return end
  local stop = can_stop(site, player, K)
  local warning = d.wrath >= WRATH_MAX - 2 and "grave-danger" or "grave-risk"
  K.station(flow, { "pd-hall." .. warning, d.wrath, WRATH_MAX }, stop and "stop-dig", { "pd-hall.grave-stop" },
    { "pd-hall.grave-consequence" })
end

local function rise(site, K, pos, count, target, tier)
  for _ = 1, count do
    local at = { x = pos.x + math.random(-4, 4), y = pos.y + math.random(-4, 4) }
    local u = K.spawn(site, DEAD[math.random(#DEAD)], at, C.boss_tier(tier)) or K.spawn(site, "big-biter", at, C.boss_tier(tier))
    if u then
      site.lists = site.lists or {}
      site.lists.guardian = site.lists.guardian or {}
      table.insert(site.lists.guardian, u)
      if target then K.attack(u, target) end
    end
  end
end

local function wake_founder(site, K, player)
  local d = site.data
  if d.founder then return end
  local boss = K.spawn(site, KIND.fauna_free_guardian, K.abs(site, 0, -2), C.boss_tier(8))
    or K.spawn(site, "behemoth-biter", K.abs(site, 0, -2), C.boss_tier(1))
  if not boss then
    if site.parent then K.say(site, { "pd-hall.grave-retry" }) end
    K.relever(site, "founder", -1, -4)
    return
  end
  d.founder = true
  site.lists = site.lists or {}
  site.lists.guardian = site.lists.guardian or {}
  table.insert(site.lists.guardian, boss)
  K.watch(site, boss, "founder")
  rendering.draw_text({ text = { "pd-legendary-cemetery.founder" }, surface = site.surface, target = { entity = boss, offset = { 0, -2.5 } },
    color = { 0.6, 0.7, 1 }, scale = 1.5, alignment = "center" })
  if player and player.character then K.attack(boss, player.character) end
  rise(site, K, K.abs(site, 0, 0), 8, player and player.character, 5)
  K.say(site, { "pd-legendary-cemetery.founder-wakes" })
end

function KIND.lever(site, key, player, entity, K)
  local d = site.data
  if key == "founder" then
    wake_founder(site, K, player)
    return
  end
  local i = tonumber(key:match("^grave%-(%d+)$"))
  local g = i and d.graves[i]
  if not g or g.dug or d.stopped then return end
  g.dug = true
  local pos = K.abs(site, g.x + 0.5, g.y + 0.5)
  d.wrath = d.wrath + (g.fate == "dead" and 2 or 1)
  if g.fate == "treasure" then
    local surface = K.surface(site)
    local chest = surface.create_entity({ name = "crash-site-chest-1", position = { pos.x, pos.y + 2 }, force = "neutral" })
    if not chest then
      g.dug, d.wrath = nil, d.wrath - 1
      K.relever(site, key, g.x + 0.5, g.y + 0.5)
      return
    end
    -- Count successful finds, not item withdrawals. These chests are never
    -- part of cargo.pay, even if they are emptied before the boss dies.
    if d.finds then d.finds = d.finds + 1 end
    local pool = loot.pools.citadel
    for _ = 1, 2 do
      local e = pool[math.random(#pool)]
      if prototypes.item[e[1]] then
        loot.deliver(chest, e[1], math.random(e[2], e[3]), C.tier(loot.roll_tier(7, 10)))
      end
    end
    K.float(site, pos, { "pd-legendary-cemetery.treasure" }, { 1, 0.85, 0.3 })
  elseif g.fate == "dead" then
    K.cloud(site, pos)
    rise(site, K, pos, math.random(2, 4), player and player.character, 3 + math.floor(d.wrath / 5))
    K.float(site, pos, { "pd-legendary-cemetery.dead" }, { 0.7, 0.7, 1 })
  else
    K.float(site, pos, { "pd-legendary-cemetery.empty" }, { 0.8, 0.8, 0.8 })
  end
  K.say(site, { "pd-legendary-cemetery.wrath", d.wrath, WRATH_MAX })
  if d.wrath >= WRATH_MAX and not d.swarm then
    d.swarm = true
    K.say(site, { "pd-legendary-cemetery.swarm" })
    K.feat(site, "cemetery-gravedigger", player)
    local origin = player and player.physical_surface_index == site.surface and player.physical_position or pos
    rise(site, K, origin, 16, player and player.character, 6)
    seal(site, K)
    wake_founder(site, K, player)
  end
end

function KIND.destroyed(site, tag, _, K)
  if tag == "founder" then
    if site.parent then
      local route = site.data.swarm and "swarm" or site.data.stopped and "sealed" or "direct"
      site.result = { "pd-hall.grave-" .. route, site.data.wrath }
      if site.data.finds then site.result = { "pd-hall.grave-finds", site.result, site.data.finds } end
      if not (site.data.stopped or site.data.swarm) then seal(site, K) end
    end
    K.say(site, { "pd-legendary-cemetery.founder-dead" })
    K.solve(site, nil)
  end
end

return KIND
