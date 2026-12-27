-- Exit inspection at the Red Director. No virtual reloads: four sealed stocks,
-- real gun magazines and two opposed belts per sector. A stamp requires both
-- a delivered standard round and a returned test round from the same pair.
local K = require("legendary.kit")
local C = require("legendary.config")
local H = {}
local function msg(key, ...) return { "pd-inspection." .. key, ... } end
local STOCK, LENGTH, DISPATCH_TICKS = 16, 13, 660
local ONE = { name = "firearm-magazine", count = 1, quality = "normal" }
local SIGNS = { { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }
local RED, GREEN = { 1, 0.34, 0.17 }, { 0.43, 1, 0.54 }
local PALE, AMBER = { 0.54, 0.9, 1 }, { 1, 0.78, 0.27 }
local function at(x,y) return { x = x+0.5, y = y+0.5 } end
local function get(site, s, key) return K.get(site, key .. s.i) end
local function links(site, s, lane) return site.lists[lane .. s.i] end

function H.brief() return msg("brief") end

function H.layout(plan, site)
  local d = site.data
  plan:fill("concrete", -64, -64, 63, 63)
  plan:wall_ring(-62, -62, 61, 61, { { -1,61 }, { 0,61 }, { 1,61 } })
  plan:fill("refined-concrete", -9,-8,9,9)
  plan:put("radar", -1,-1, { force = "legend", key = "core", invincible = true, locked = true,
    sealed = true, required = true, quality = C.boss_tier(12) })
  plan:lever("recall", 6, 0)
  plan:lever("start", 0, 47)
  for y = 4, 36 do
    plan:put("transport-belt", 0, y, { dir = "south", force = "legend", locked = true,
      fixed = true, sealed = true, invincible = true, required = true, list = "dispatch" })
  end
  plan:fill("hazard-concrete-left", -2, 37, 2, 40)
  d.phase, d.sectors = "lesson", {}
  for i, side in ipairs(SIGNS) do
    local sx, sy = side[1], side[2]
    local y = 24*sy
    local s = { i = i, sx = sx, sy = sy, y = y, lever = at(sx*18, sy*46), issued = 0, next = 0 }
    d.sectors[i] = s
    plan:fill("refined-concrete", sx*21-12,y-6,sx*21+12,y+6)
    plan:fill("hazard-concrete-left", sx*18-3,sy*46-2,sx*18+3,sy*46+2)
    plan:put("iron-chest", sx*12,y, { force = "legend", locked = true, sealed = true, required = true, key = "stock" .. i })
    plan:put("steel-chest", sx*12,y+sy*3, { force = "legend", locked = true, sealed = true, required = true, key = "bin" .. i })
    plan:put("gun-turret", sx*27-1,y-1, { force = "legend", locked = true, sealed = true, required = true, key = "gun" .. i })
    for _, lane in ipairs({ "out", "back" }) do
      for n = 1, LENGTH do
        local x = sx*(lane == "out" and 12+n or 13+LENGTH-n)
        plan:put("transport-belt", x, y+(lane == "out" and 0 or sy*3), {
          dir = ((lane == "out") == (sx > 0)) and "east" or "west", list = lane .. i,
          force = "legend", locked = true, fixed = true, sealed = true, required = true })
      end
    end
    plan:lever("switch-" .. i, sx*18, sy*46)
    -- Two flanking approaches to the switch, outside the gun's direct line.
    plan:wall_line(sx*22-4,sy*36,sx*22+4,sy*36)
    plan:wall_line(sx*38,sy*24-4,sx*38,sy*24+4)
  end
end

local function status(s, key, colour)
  if s.status == key then return end
  s.status = key
  if s.label and s.label.valid then s.label.text, s.label.color = msg(key, s.i), colour end
end

local function switch(s)
  if s.route and s.route.valid then
    s.route.text = msg(s.divert and "to-bin" or "to-gun", s.i)
    s.route.color = s.divert and AMBER or PALE
  end
end

local function set_active(gun, value)
  if gun and gun.valid then gun.disabled_by_script = not value end
end

function H.built(site)
  local d = site.data
  local core = K.get(site, "core")
  K.watch(site, core, "core")
  d.shield = K.circle(site, at(0,0), 5, { 0.94, 0.18, 0.1, 0.32 }, nil, true, true)
  K.text(site, at(0,-4), msg("core"), RED, 1.4, nil, true)
  K.text(site, at(6,-2), msg("recall"), AMBER, 1.05, nil, true)
  K.text(site, at(0,53), msg("entry"), PALE, 1.1, nil, true)
  d.start_label = K.text(site, at(0,44), msg("start"), RED, 1.2, nil, true)
  for _, s in ipairs(d.sectors) do
    local stock = get(site, s, "stock")
    s.remaining = stock.insert({ name = ONE.name, count = STOCK, quality = ONE.quality })
    set_active(get(site,s,"gun"), false)
    local p = s.lever
    s.route = K.text(site, {p.x,p.y-2.2}, "", PALE, 1, nil, true)
    s.label = K.text(site, {p.x,p.y+2.2}, msg("idle", s.i), PALE, 1.1, nil, true)
    s.wire = K.keep(site, K.line(site, stock.position, core.position, RED, nil, 3, 0.6), true)
    K.keep(site, K.line(site, p, at(25*s.sx, s.y+3*s.sy), AMBER, nil, 2, 0.4), true)
    K.text(site, at(12*s.sx,s.y-2*s.sy), msg("buffer", s.i, s.remaining), PALE, 1, nil, true)
    -- Sector 1 has the same eastbound receiver sign as the Transfer Point.
    K.text(site, at(12*s.sx,s.y+5*s.sy), { "", s.sx < 0 and "→ " or "← ", msg("bin", s.i) }, AMBER, 1, nil, true)
    switch(s)
  end
end

-- Never compact these arrays: a replacement belt or rotated link is a cut,
-- not a shorter functioning line. Validate the entire original path on issue
-- and receipt. There is only one item in flight per sector at a time.
local function intact(site, s)
  if not (get(site,s,"stock") and get(site,s,"gun") and get(site,s,"bin")) then return false end
  for _, lane in ipairs({ "out", "back" }) do
    local belts = links(site, s, lane)
    if not belts or #belts ~= LENGTH then return false end
    local east = (lane == "out") == (s.sx > 0)
    for n, belt in ipairs(belts) do
      if not belt.valid or belt.surface_index ~= site.surface or belt.direction ~= (east and defines.direction.east or defines.direction.west) then return false end
      local x = s.sx*(lane == "out" and 12+n or 13+LENGTH-n)
      local y = s.y+(lane == "out" and 0 or s.sy*3)
      local p = belt.position
      if math.floor(p.x) ~= x or math.floor(p.y) ~= y then return false end
    end
  end
  return true
end

local function start(site)
  local d = site.data
  if d.phase ~= "lesson" and d.phase ~= "ready" then return end
  d.phase = "live"
  if d.start_label.valid then d.start_label.text = msg("live") end
  for _, s in ipairs(d.sectors) do
    if not s.stamped then set_active(get(site,s,"gun"), true) end
  end
  K.say(site, msg("live"))
end

local function cut(site, s)
  s.cut = true
  if s.wire.valid then s.wire.destroy() end
  status(s, "cut", RED)
  -- Nothing is taken from a broken line. The gun can spend its last rounds.
  start(site)
end

local function stamp(site, s)
  s.stamped = true
  if s.wire.valid then s.wire.color = GREEN end
  set_active(get(site,s,"gun"), false)
  status(s, "stamp", GREEN)
  if site.data.phase == "lesson" then
    site.data.phase = "ready"
    K.say(site, msg("ready"))
  else
    K.say(site, msg("stamp", s.i))
  end
end

local function line_at(site, s, lane, n)
  return links(site,s,lane)[n].get_transport_line(defines.transport_line.left_line)
end

local function post(site, s, lane, tick)
  local line = line_at(site, s, lane, 1)
  if #line ~= 0 or not line.can_insert_at_back() then return false end
  if not line.insert_at_back(ONE, 1) then return false end
  local entry = line.get_detailed_contents()[1]
  -- The identity lasts only while on transport lines; never cache LuaItemStack.
  s.flight = { lane = lane, id = entry and entry.unique_id, tick = tick }
  return true
end

-- A jam is not a cut. Point to the actual blockage; the original belt
-- remains destructible and the sorter never copies or refunds its cargo.
local function jam(site, s, target, tick)
  status(s, "jam", RED)
  if tick < (s.mark_again or 0) then return end
  s.mark_again = tick + 120
  K.circle(site, target.position, 1.6, RED, 120, false)
  K.line(site, s.lever, target.position, RED, 120, 3, 0.6)
end

local function issue(site, s, tick)
  local stock = get(site,s,"stock")
  if s.remaining <= 0 or stock.get_item_count(ONE.name) == 0 then cut(site, s); return end
  if #line_at(site, s, "out", 1) > 0 then jam(site, s, links(site,s,"out")[1], tick); return end
  if stock.remove_item(ONE) ~= 1 then return end
  if not post(site, s, "out", tick) then
    stock.insert(ONE) -- return to the exact slot just freed in the sealed source
    jam(site, s, links(site,s,"out")[1], tick)
    return
  end
  s.issued, s.remaining = s.issued+1, s.remaining-1
  s.test = s.issued % 2 == 0
  if not s.test then s.accepted = false end
  if s.test and not s.accepted then status(s, "unpaired", RED)
  else status(s, s.test and "test" or "normal", s.test and AMBER or PALE) end
end

-- A late or intercepted magazine cannot be replaced with an identical player
-- item: only the ID registered on this lane can ever move to the next stage.
local function receive(site, s, tick)
  local f = s.flight
  local line = line_at(site,s,f.lane,LENGTH)
  if #line == 1 then
    local row = line.get_detailed_contents()[1]
    if f.id and row and row.unique_id == f.id and row.stack.valid_for_read and row.stack.name == ONE.name
      and row.stack.count == 1 and row.stack.quality.name == ONE.quality then
      local at_end = line.get_line_item_position(row.position)
      local last = links(site,s,f.lane)[LENGTH]
      if K.dist(at_end, last.position) <= 0.8 then
        local route = f.lane == "back" and "bin" or s.divert and "back" or "gun"
        if (route == "back" and not line_at(site,s,"back",1).can_insert_at_back())
          or (route ~= "back" and not get(site,s,route).can_insert(ONE)) then
          jam(site, s, route == "back" and links(site,s,"back")[1] or get(site,s,route), tick)
          return
        end
        -- Exactly one proven, full normal magazine on this terminal. Persist
        -- it in the sorter's hand until the destination actually accepts it.
        if line.remove_item(ONE) ~= 1 then return end
        s.hand, s.flight = route, nil
        if f.lane == "out" then s.divert = false; switch(s) end
        return
      end
    end
  end
  if tick-f.tick > 1800 then
    -- Observe, never clear or refund, a blocked or foreign belt.
    for n = 1, LENGTH do
      for _, row in ipairs(line_at(site,s,f.lane,n).get_detailed_contents()) do
        if f.id and row.unique_id == f.id then
          f.tick = tick
          jam(site, s, links(site,s,f.lane)[n], tick)
          return
        end
      end
    end
    s.flight, s.accepted, s.next = nil, false, tick+60
    status(s,"missing",RED)
  end
end

local function deliver(site,s,tick)
  if s.hand == "back" then
    if post(site,s,"back",tick) then
      s.hand = nil
      status(s, s.test and s.accepted and "returning-x" or "returning", AMBER)
    else jam(site, s, links(site,s,"back")[1], tick) end
    return
  end
  local target = get(site,s,s.hand)
  if target.insert(ONE) ~= 1 then jam(site, s, target, tick); return end
  local back = s.hand == "bin"
  s.hand, s.next = nil, tick+90
  if back and s.test and s.accepted then stamp(site, s); return end
  if not back and not s.test then
    s.accepted = true
    status(s, "now", GREEN)
    if site.data.phase == "lesson" then K.say(site, msg("first")) end
    return
  end
  s.accepted = false
  status(s, "wrong", RED)
  if site.data.phase == "live" then
    local crew = K.players(site)
    if #crew > 0 and #K.list(site, "guardian") < 4 then
      local drone = K.spawn(site, "bob-robot-gun-drone", at(0,0), C.boss_tier(2)) or K.spawn(site, "medium-biter", at(0,0))
      if drone then
        site.lists.guardian = site.lists.guardian or {}
        table.insert(site.lists.guardian, drone)
        K.attack(drone, crew[1].char)
      end
    end
  end
end

-- Cinematic delivery only. The physical magazines above, not the crate's
-- position, establish the four independent inspection stamps.
local function dispatch(site, tick)
  local d = site.data
  local elapsed = tick - d.started
  if elapsed < DISPATCH_TICKS then
    local y = 4.5 + 33 * elapsed / DISPATCH_TICKS
    if d.crate.valid then d.crate.target = { 0.5, y } end
    if d.ticket.valid then d.ticket.target = { 0.5, y-1.6 } end
    return
  end
  K.effect(site, "spark-explosion", at(0,38))
  d.recall_complete = true
  site.result, d.extra_stacks = msg("shipped"), 4 -- older contracts still pay four lots of repairs
  K.say(site, site.result)
  K.solve(site, site.finisher and site.finisher.valid and site.finisher or nil)
end

function H.tick(site, ctx)
  local d, t = site.data, ctx.tick
  if d.phase == "dispatch" then dispatch(site,t); return end
  if d.phase == "assault" or d.phase == "recall" or t % 18 ~= 0 then return end
  local live, stamped = 0, 0
  for i, s in ipairs(d.sectors) do
    if not s.cut and not s.stamped then
      if not intact(site,s) then cut(site, s)
      elseif d.phase == "live" or i == 1 and d.phase == "lesson" then
        if s.flight then receive(site,s,t) end
        if s.hand then deliver(site,s,t)
        elseif not s.flight and t >= s.next then issue(site,s,t) end
      end
    end
    if s.stamped then stamped = stamped+1 elseif not s.cut then live = live+1 end
  end
  d.live, d.stamped = live, stamped
  if live ~= 0 then return end
  if d.shield.valid then d.shield.destroy() end
  local core = K.get(site,"core")
  if not core then return end
  site.sections = {}
  for i,s in ipairs(d.sectors) do site.sections[i] = s.stamped == true end
  if stamped == 4 then
    d.phase = "recall"
    K.say(site, msg("authorised"))
    K.circle(site, at(6,0), 2.2, GREEN, nil, false, true)
  else
    d.phase = "assault"
    core.destructible = true
    K.say(site, { "pd-legendary-director.shield" })
  end
end

local function divert(s)
  if s.cut or s.stamped then return end
  s.divert = not s.divert
  switch(s)
end

function H.lever(site, key, player, entity)
  local d = site.data
  local x, y = K.rel(site, entity.position)
  local i = tonumber(key:match("^switch%-(%d)$"))
  if i then
    divert(d.sectors[i])
    K.relever(site,key,x,y)
  elseif key == "start" then start(site)
  elseif key == "recall" then
    if d.phase ~= "recall" then
      K.relever(site,key,x,y)
      player.print(msg("locked"))
      return
    end
    d.phase, d.started, d.operator = "dispatch", K.now(site), player.index
    K.commit_finish(site, player)
    local core = K.get(site,"core")
    if core then core.destroy() end
    -- The crate is a projection. The only material hive comes from settlement.
    d.crate = K.keep(site, rendering.draw_sprite({ surface = site.surface, sprite = "item/radar",
      target = at(0,4), x_scale = 2.2, y_scale = 2.2, tint = AMBER }), true)
    d.ticket = K.text(site, at(0,2), msg("case"), GREEN, 1.15, nil, true)
    K.say(site, msg("dispatch"))
  end
end

function H.action(site, player, action)
  local i = tonumber(action:match("^switch([1-4])$"))
  local s = i and site.data.sectors[i]
  if s and K.dist(player.physical_position, s.lever) <= 5 then divert(s) end
end

function H.destroyed(site, tag)
  if tag == "core" and site.data.phase == "assault" then
    site.result = msg("assaulted", site.data.stamped)
    K.say(site, { "pd-legendary-director.dead" })
    K.solve(site, nil)
  end
end

function H.solved(site)
  for _, s in ipairs(site.data.sectors) do set_active(get(site,s,"gun"), false) end
  K.text(site, at(0,38), site.result, GREEN, 1.3, nil, true)
end

function H.hud(site, player, flow)
  local d = site.data
  local lesson = d.phase == "lesson" and d.sectors[1].status
  for i, s in ipairs(d.sectors) do
    if not s.cut and not s.stamped and K.dist(player.physical_position, s.lever) <= 5 then
      local load = (s.flight or s.hand) and (s.test and "X" or "O") or "—"
      if s.flight and s.flight.lane == "back" then load = (s.sx < 0 and "→ " or "← ") .. load end
      local hint = i == 1 and lesson and msg("lesson-stock", msg(lesson, i), s.remaining)
        or msg("remaining", i, s.remaining, load)
      if s.status == "jam" then hint = msg("jam", i) end
      K.station(flow, hint, "switch" .. i, msg(s.divert and "straight" or "return"),
        s.status == "jam" and msg("jam-help") or msg("spring"))
      return
    end
  end
  K.station(flow, lesson and msg(lesson, 1) or msg("phase-" .. d.phase, d.stamped or 0, d.live or 4))
end

return H
