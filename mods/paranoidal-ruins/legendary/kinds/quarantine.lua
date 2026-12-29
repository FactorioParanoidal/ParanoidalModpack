-- The Plague Quarantine: a sealed research station overgrown with spore pods. Inside, an infection
-- meter grows (much faster in spore clouds); a full meter poisons and slows. Decontamination
-- showers reset it and recharge in twenty seconds. Take three samples from the infected labs - each
-- releases a spore burst and the infected - and the central lab opens.
local C = require("legendary.config")

local KIND = { name = "quarantine", tier = "citadel", size = 96, weight = 1, relic = "pd-relic-healing-spring" }

local LABS = { { -32, -32 }, { 31, -32 }, { -32, 31 } }
local SHOWERS = { { -4, 38 }, { -20, 0 }, { 19, 0 }, { 0, -22 } }

function KIND.layout(plan, site)
  local rng, d = plan.rng, site.data
  plan:fill(function(x, y) return ((x + 2 * y) % 7 == 0) and "acid-refined-concrete" or "concrete" end, -48, -48, 47, 47)
  plan:fill("hazard-concrete-left", -48, 44, 47, 47)
  plan:wall_ring(-46, -46, 45, 45, { { -1, 45 }, { 0, 45 } })
  -- central lab
  plan:fill("lab-white", -8, -8, 7, 7)
  plan:wall_ring(-9, -9, 8, 8, { { -1, 8 }, { 0, 8 } })
  for x = -1, 0 do plan:put(C.WALL, x, 8, { force = "legend", invincible = true, locked = true, list = "door" }) end
  plan:vault(-3, -3)
  plan:vault(2, -3)
  -- infected labs with samples
  for i, l in ipairs(LABS) do
    plan:fill("green-refined-concrete", l[1] - 6, l[2] - 6, l[1] + 6, l[2] + 6)
    plan:wall_ring(l[1] - 7, l[2] - 7, l[1] + 7, l[2] + 7, { { l[1], l[2] + (l[2] < 0 and 7 or -7) }, { l[1] + 1, l[2] + (l[2] < 0 and 7 or -7) } })
    plan:put("lab", l[1] - 4, l[2] - 4, { force = "neutral", invincible = true, locked = true, sealed = true })
    plan:lever("sample-" .. i, l[1] + 2, l[2] + 1)
  end
  for i, s in ipairs(SHOWERS) do plan:lever("shower-" .. i, s[1], s[2]) end
  -- Spores can slow a shortcut, but a solid pod must not seal a lab.
  if site.parent then
    plan:reserve(-1, 9, 0, 11)
    plan:reserve(-1, 42, 0, 44)
    for _, l in ipairs(LABS) do
      local y = l[2] + (l[2] < 0 and 7 or -7)
      plan:reserve(l[1], y - 2, l[1] + 1, y + 2)
    end
  end
  -- spore pods
  d.pods = {}
  for _ = 1, 22 do
    local x, y = rng.next(-42, 40), rng.next(-42, 40)
    if plan:put("bob-hardened-bile", x, y, { force = "neutral", invincible = true, locked = true }) or
       plan:put("big-sand-rock", x, y, { force = "neutral", invincible = true, locked = true }) then
      d.pods[#d.pods + 1] = { x + 1, y + 1 }
    end
  end
  d.meter, d.samples, d.taken = {}, 0, {}
end

function KIND.built(site, K)
  for i, s in ipairs(SHOWERS) do
    local text = site.parent and { "pd-hall.wash-number", i } or { "pd-legendary-quarantine.shower-label" }
    local pos = K.abs(site, s[1] + 0.5, s[2] - 1.5)
    K.text(site, pos, text, { 0.5, 0.9, 1 }, 1, nil, true)
  end
  if site.parent then
    for i, l in ipairs(LABS) do
      K.text(site, K.abs(site, l[1] + 2.5, l[2] - 1), { "pd-hall.sample-number", i }, { 1, 0.8, 0.3 }, 1, nil, true)
    end
    for _, pod in ipairs(site.data.pods) do
      K.circle(site, K.abs(site, pod[1], pod[2]), 6, { 0.5, 1, 0.2, 0.35 }, nil, false, true)
    end
  end
  for _, pod in ipairs(site.data.pods) do K.light(site, K.abs(site, pod[1], pod[2]), 0.7, { 0.4, 1, 0.2 }, true) end
end

function KIND.tick(site, ctx, K)
  local d = site.data
  -- spores
  if ctx.tick % 180 < 6 and #d.pods > 0 then
    for _ = 1, 3 do
      local pod = d.pods[math.random(#d.pods)]
      K.cloud(site, K.abs(site, pod[1] + math.random(-3, 3), pod[2] + math.random(-3, 3)))
    end
  end
  -- Infection belongs to a body, not a connection. Binding the entity
  -- also distinguishes a respawn from a reconnect with the same index.
  if site.parent then d.hosts = d.hosts or {} end
  for _, p in ipairs(ctx.players) do
    local id = p.player.index
    if site.parent and d.hosts[id] ~= p.char then
      if d.hosts[id] then d.meter[id] = nil end
      d.hosts[id] = p.char
    end
    local m = d.meter[id] or 0
    if p.inside then
      local gain = 0.15
      for _, pod in ipairs(d.pods) do
        if (p.rx - pod[1]) ^ 2 + (p.ry - pod[2]) ^ 2 < 36 then gain = 1 break end
      end
      m = math.min(100, m + gain)
    else
      m = math.max(0, m - 1)
    end
    d.meter[id] = m
    if m >= 100 then
      -- First saturation counts for the whole team, even after a wash or respawn.
      if site.cargo and site.cargo.finds then d.saturated = true end
      K.damage(p.char, 1.5, "poison")
      K.stick(site, p.char, "slowdown-sticker")
    end
    if p.inside and p.char.valid then
      local n = math.floor(m / 10 + 0.5)
      rendering.draw_text({ text = { "pd-legendary-quarantine.meter", string.rep("|", n) .. string.rep(".", 10 - n) },
        surface = site.surface, target = { entity = p.char, offset = { 0, -2.6 } }, players = { p.player },
        color = m >= 100 and { 1, 0.2, 0.2 } or { 0.5, 1, 0.3 }, scale = 1.1, alignment = "center", time_to_live = 7 })
    end
  end
end

-- Relever runs on the world clock; the actual switch is authoritative, even
-- after sleeping through a cooldown or a failed attempt to recreate it.
function KIND.hud(site, player, flow, K)
  local d, pos = site.data, player.physical_position
  local nearest, distance, index
  for i = 1, #SHOWERS do
    local e = K.get(site, "shower-" .. i)
    if e then
      local r = K.dist(pos, e.position)
      if not distance or r < distance then nearest, distance, index = e.position, r, i end
    end
  end
  local host = d.hosts and d.hosts[player.index]
  local value = host and host ~= player.character and 0 or math.floor(d.meter[player.index] or 0)
  local status = { "pd-hall.wash-wait", value, d.samples }
  if nearest then
    local dx, dy = nearest.x - pos.x, nearest.y - pos.y
    local dir = (math.abs(dy) > 2 and (dy > 0 and "↓" or "↑") or "") .. (math.abs(dx) > 2 and (dx > 0 and "→" or "←") or "")
    status = { "pd-hall.wash-next", value, d.samples, index, dir, math.ceil(distance) }
  end
  K.station(flow, status, nil, nil, { "pd-hall.wash-route" })
end

function KIND.depart(site, id)
  local d = site.data
  if d.meter then d.meter[id] = nil end
  if d.hosts then d.hosts[id] = nil end
end

function KIND.solved(site)
  if site.parent then site.data.hosts, site.data.meter = nil, {} end
end

function KIND.lever(site, key, player, entity, K)
  local d = site.data
  local s = tonumber(key:match("^shower%-(%d)$"))
  if s and SHOWERS[s] then
    if site.parent and K.get(site, key) ~= entity then return end
    local pos = entity.position
    for _, p in ipairs(K.players(site, 0)) do
      local dist2 = (p.pos.x - pos.x) ^ 2 + (p.pos.y - pos.y) ^ 2
      if dist2 < 25 or (site.parent and dist2 <= 25) then
        d.meter[p.player.index] = 0
        p.player.print({ "pd-legendary-quarantine.clean" }, { color = { 0.5, 0.9, 1 } })
      end
    end
    K.effect(site, "water-splash", pos)
    if site.parent then
      site.ents[key] = nil
      K.text(site, pos, { "pd-hall.wash-off" }, { 0.9, 0.7, 0.4 }, 1, K.ticks(20))
    end
    K.relever(site, key, SHOWERS[s][1] + 0.5, SHOWERS[s][2] + 0.5, K.ticks(20))
    return
  end
  local i = tonumber(key:match("^sample%-(%d)$"))
  if not LABS[i] or d.taken[i] then return end
  d.taken[i] = true
  d.samples = d.samples + 1
  local l = LABS[i]
  for _ = 1, 6 do K.cloud(site, K.abs(site, l[1] + math.random(-5, 5), l[2] + math.random(-5, 5))) end
  for _ = 1, 4 do
    local z = K.spawn(site, "bm_fake_human_melee_3", K.abs(site, l[1] + math.random(-5, 5), l[2] + math.random(-5, 5)), C.boss_tier(4))
      or K.spawn(site, "big-biter", K.abs(site, l[1], l[2]), C.boss_tier(4))
    if z then
      site.lists = site.lists or {}
      site.lists.guardian = site.lists.guardian or {}
      table.insert(site.lists.guardian, z)
      if player and player.character then K.attack(z, player.character) end
    end
  end
  K.say(site, { "pd-legendary-quarantine.sample", d.samples, #LABS })
  if d.samples >= #LABS then
    K.destroy_list(site, "door")
    K.say(site, { "pd-legendary-quarantine.open" })
    d.open = true
  end
end

function KIND.step(site, p, K)
  if site.data.open and p.rx > -8 and p.rx < 8 and p.ry > -8 and p.ry < 8 then K.solve(site, p.player) end
end

return KIND
