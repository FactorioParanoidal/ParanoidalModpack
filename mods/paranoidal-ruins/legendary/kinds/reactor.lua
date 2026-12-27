-- Reactor "Half-Life": the old reactor wakes when someone walks in, and a countdown starts. Three
-- coolant pumps are broken: bring 20 repair packs into each pump's service hatch and pull its
-- lever. Radiation grows towards the core; mutants crawl out of the wreckage. If time runs out the
-- reactor goes up in a nuclear blast and takes the reward with it.
local C = require("legendary.config")

local KIND = { name = "reactor", tier = "citadel", size = 96, weight = 1, relic = "pd-relic-heart-of-reactor" }

local PUMPS = { { -36, -36 }, { 35, -36 }, { -1, 38 } }
local NEED = 20
local function service(key, ...) return { "pd-trail.coolant-" .. key, ... } end
local function dose(distance) return 0.25 + 2.2 * math.max(0, 1 - distance / 46) end
local function msg(key, ...) return { "pd-hall.reactor-" .. key, ... } end

function KIND.layout(plan, site)
  local d = site.data
  plan:fill(function(x, y) return ((x * y) % 13 == 0) and "nuclear-ground" or "concrete" end, -48, -48, 47, 47)
  plan:disc("nuclear-ground", 0, 0, 18, 0.7)
  plan:wall_ring(-46, -46, 45, 45, { { -1, 45 }, { 0, 45 }, { -46, -1 }, { -46, 0 } })
  plan:put("nuclear-reactor", -3, -3, { force = "legend", key = "core", invincible = true, locked = true, sealed = true })
  d.pumps = {}
  if site.parent then d.order = {} end
  for i, p in ipairs(PUMPS) do
    plan:fill("hazard-concrete-left", p[1] - 3, p[2] - 3, p[1] + 3, p[2] + 3)
    plan:put("storage-tank", p[1] - 1, p[2] - 1, { force = "legend", invincible = true, locked = true, sealed = true })
    plan:put("steel-chest", p[1] + 2, p[2] + 2, { force = "neutral", key = "hatch-" .. i, invincible = true, locked = true, required = true })
    plan:lever("pump-" .. i, p[1] - 3, p[2] + 2)
    d.pumps[i] = false
  end
  plan:scatter({ "crash-site-spaceship-wreck-medium-1", "crash-site-spaceship-wreck-medium-2", "crash-site-spaceship-wreck-medium-3" },
    14, { force = "neutral", invincible = true, locked = true, sealed = true }, { -40, -40, 39, 39 })
  plan:fill("refined-concrete", -44, -10, -38, 9)
  plan:vault(-42, -2)
  plan:vault(-42, 1)
  -- decorations last: they take tiles
  plan:sprinkle({ "big-scorchmark", "medium-scorchmark" }, 30)
end

function KIND.built(site, K)
  for i, p in ipairs(PUMPS) do
    K.text(site, K.abs(site, p[1] + 0.5, p[2] - 3.5), { "pd-legendary-reactor.pump", i, NEED }, { 0.6, 0.9, 1 }, 1.1, nil, true)
  end
  if site.parent then
    -- E.arrival is outside K.inside. Mark the actual inclusive start line,
    -- not the door a few steps farther north.
    K.keep(site, K.line(site, K.abs(site, -5, site.half), K.abs(site, 6, site.half), {1, 0.45, 0.1}, nil, 6), true)
    K.text(site, K.abs(site, 0.5, site.half + 1.5), msg("line", NEED * #PUMPS, K.clock(K.ticks(600))),
      {1, 0.8, 0.4}, 1, nil, true)
  end
  K.light(site, K.abs(site, 0, 0), 4, { 0.3, 1, 0.3 }, true)
end

-- All grades count, including partly used tools. The display and switch
-- use exactly the same price and acceptance predicate.
local PRICE = { { "repair-pack", NEED } }

function KIND.tick(site, ctx, K)
  local d = site.data
  if not d.deadline then
    for _, p in ipairs(ctx.players) do
      if p.inside then
        d.deadline = ctx.tick + K.ticks(600)
        K.say(site, { "pd-legendary-reactor.wake", math.floor(K.ticks(600) / 3600) })
        K.sound(site, "utility/alert_destroyed", p.pos)
        break
      end
    end
    return
  end
  local left = d.deadline - ctx.tick
  if ctx.tick % 60 < 6 then
    K.text(site, K.abs(site, 0, -5), { "pd-legendary-reactor.timer", K.clock(left) }, left < 3600 and { 1, 0.2, 0.2 } or { 1, 0.8, 0.2 }, 2, 61)
  end
  -- radiation
  for _, p in ipairs(ctx.players) do
    if p.inside then
      local dist = math.sqrt(p.rx * p.rx + p.ry * p.ry)
      K.damage(p.char, dose(dist), "poison")
    end
  end
  -- mutants
  d.next_mutants = d.next_mutants or ctx.tick + K.ticks(40)
  if site.parent and d.next_mutants < d.deadline and d.next_mutants-ctx.tick <= 300
    and d.next_mutants > ctx.tick and (d.vent ~= d.next_mutants or not (d.vent_circle and d.vent_circle.valid)) then
    d.vent = d.next_mutants
    local ttl = d.next_mutants-ctx.tick
    d.vent_circle = K.circle(site,K.abs(site,0,7),6.5,{1,0.43,0.2},ttl,false)
    d.vent_text = K.text(site,K.abs(site,0,11),service("vent"),{1,0.58,0.3},1.15,ttl)
  end
  if ctx.tick >= d.next_mutants then
    d.next_mutants = ctx.tick + K.ticks(40)
    if #K.list(site, "guardian") < 12 then
      for _ = 1, 3 do
        local unit = K.spawn(site, math.random() < 0.5 and "big-spitter" or "medium-spitter", K.abs(site, math.random(-6, 6), math.random(5, 9)), C.boss_tier(4))
        if unit then
          site.lists = site.lists or {}
          site.lists.guardian = site.lists.guardian or {}
          table.insert(site.lists.guardian, unit)
          if #ctx.players > 0 then
            K.attack(unit, ctx.players[math.random(#ctx.players)].char)
          end
        end
      end
    end
  end
  if left <= 0 then
    local surface = ctx.surface
    if C.ferocity().truce then
      K.effect(site, "nuke-explosion", K.abs(site, 0, 0))
    else
      surface.create_entity({ name = "atomic-rocket", position = K.abs(site, 0, 0), target = K.abs(site, 0, 0), speed = 1, force = C.FORCE })
    end
    if site.parent then
      local count = 0
      for _, active in ipairs(d.pumps) do if active then count = count+1 end end
      site.result = service("loss", count)
    end
    K.feat(site, "reactor-meltdown", nil)
    K.ruin(site, { "pd-legendary-reactor.meltdown" })
  end
end

function KIND.lever(site, key, player, entity, K)
  local i = tonumber(key:match("^pump%-(%d)$"))
  local d = site.data
  if not PUMPS[i] or d.pumps[i] or (d.deadline and K.now(site) >= d.deadline) then return end
  if site.parent and not d.deadline then
    K.relever(site, key, PUMPS[i][1] - 2.5, PUMPS[i][2] + 2.5)
    return
  end
  local hatch = K.get(site, "hatch-" .. i)
  local inv = hatch and hatch.get_inventory(defines.inventory.chest)
  local paid, left
  if inv then paid, left = K.debit(inv, PRICE, true) end
  if not paid then
    if player then player.print(site.parent and left and msg("missing", i, left) or { "pd-legendary-reactor.need", NEED }) end
    K.relever(site, key, PUMPS[i][1] - 2.5, PUMPS[i][2] + 2.5)
    return
  end
  d.pumps[i], d.gauge_at = true, nil
  if d.order then d.order[#d.order+1] = i end
  local running = 0
  for _, v in ipairs(d.pumps) do if v then running = running + 1 end end
  K.say(site, { "pd-legendary-reactor.pump-on", running, #PUMPS })
  K.line(site, K.abs(site, PUMPS[i][1] + 0.5, PUMPS[i][2] + 0.5), K.abs(site, 0, 0), { 0.3, 0.6, 1, 0.8 }, 600, 6)
  if running >= #PUMPS then
    if d.order and #d.order == #PUMPS then
      site.result = service("result",table.concat(d.order," → "),K.clock(d.deadline-K.now(site)))
    end
    K.say(site, { "pd-legendary-reactor.stable" })
    if d.deadline and d.deadline - K.now(site) < 3600 then K.feat(site, "reactor-photo-finish", player) end
    K.solve(site, player)
  end
end

-- One movable crew marker. It follows the original hatch until the actual
-- price is present, then points at the switch. Merely marking never pays.
local function next_pump(d, start)
  for offset = 1, #PUMPS do
    local i = (start + offset - 1) % #PUMPS + 1
    if not d.pumps[i] then return i end
  end
end

function KIND.action(site, player, action, K)
  local d = site.data
  if action ~= "focus" or not site.parent or site.state ~= "dormant" or not d.deadline
    or player.physical_surface_index ~= site.surface or K.now(site) >= d.deadline then return end
  d.focus = next_pump(d, d.focus or 3)
  d.gauge_at = nil
end

local function point_to(site, i, ready, K)
  local d, p = site.data, PUMPS[i]
  local target = i * (ready and -1 or 1)
  if d.pin and d.pin.valid and d.target == target then return end
  local at = K.abs(site, p[1]+(ready and -2.5 or 2.5), p[2]+2.5)
  local color = ready and {0.5,1,0.6} or {1,0.82,0.32}
  if d.pin and d.pin.valid then d.pin.target, d.pin.color = at, color
  else d.pin = K.circle(site,at,1.55,color,nil,false,true) end
  d.target = target
end

function KIND.hud(site, player, flow, K)
  local d = site.data
  if not d.deadline then
    K.station(flow, msg("line", NEED * #PUMPS, K.clock(K.ticks(600))))
    return
  end
  -- Sample once per room per HUD update, not once per viewer and panel.
  local now = K.now(site)
  if d.gauge_at ~= now then
    d.gauge_at, d.gauges = now, {}
    if not d.focus or d.pumps[d.focus] then d.focus = next_pump(d, d.focus or 2) end
    for i = 1, #PUMPS do
      local hatch = not d.pumps[i] and K.get(site, "hatch-" .. i)
      local inv = hatch and hatch.get_inventory(defines.inventory.chest)
      local left = NEED
      if inv then
        local _, missing = K.debit(inv, PRICE, true, true)
        left = missing
      end
      d.gauges[i] = d.pumps[i] and msg("on") or left == 0 and msg("pull") or ((NEED-left) .. "/" .. NEED)
      if d.focus == i then point_to(site,i,left == 0,K) end
    end
  end
  local at = player.physical_position
  local rate = K.inside(site,at) and dose(K.dist(at,site)) * C.ferocity().damage * 60/C.TICK_INTERVAL or 0
  K.station(flow, msg("gauges", d.gauges[1], d.gauges[2], d.gauges[3], K.clock(d.deadline - now)),
    d.focus and "focus", service("target",d.focus or 3), service("tip",string.format("%.1f",rate)))
end

function KIND.sleep(site, K)
  if not site.parent then return end
  local d = site.data
  if d.vent_circle and d.vent_circle.valid then d.vent_circle.destroy() end
  if d.vent_text and d.vent_text.valid then d.vent_text.destroy() end
  d.vent, d.vent_circle, d.vent_text = nil, nil, nil
end

return KIND
