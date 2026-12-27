-- The Frozen Moment. A recording is a short path plus ONE authenticated final
-- gesture, never a cloned character. Only the engineer who made a take rewinds.
local C = require("legendary.config")
local K = require("legendary.kit")
local H = { no_levers = true }
local function msg(key, ...) return { "pd-echo." .. key, ... } end
local START = { x = 0.5, y = 35.5 }
local A, B = { x = -17.5, y = 28.5 }, { x = 17.5, y = 9.5 }
local TRACK = { { -6.5, 13.5 }, { -6.5, 2.5 }, { 0.5, 2.5 }, { 0.5, -10.5 }, { 6.5, -10.5 }, { 6.5, -23.5 } }
local END = { x = 6.5, y = -23.5 }
local GATES = { 20, -2 }
local COLOURS = { { 0.26, 0.91, 1, 0.86 }, { 1, 0.65, 0.21, 0.9 } }
local ICE, GOLD = COLOURS[1], COLOURS[2]
local MINT, PURPLE = { 0.55, 1, 0.65 }, { 0.85, 0.64, 1 }
local TAKE_LIMIT = 90 * 60
local function near(pos, target, r) return (pos.x - target.x)^2 + (pos.y - target.y)^2 <= r*r end
local function pos(x, y) return { x = x, y = y } end

function H.brief() return msg("brief") end

function H.layout(plan, site)
  site.echo_chamber = true
  plan:fill("black-refined-concrete", -48, -48, 47, 47)
  plan:fill("refined-concrete", -25, -36, 25, 45)
  plan:wall_ring(-26, -37, 26, 46, { { -1, 46 }, { 0, 46 }, { 1, 46 } })
  for i, y in ipairs(GATES) do
    for x = -25, 25 do
      local gate = math.abs(x) <= 2
      plan:wall(x, y, nil, gate and ("lock-" .. i) or nil)
    end
    plan:fill("hazard-concrete-left", -2, y + 1, 2, y + 1)
  end
  for _, p in ipairs({ START, A, B, END }) do plan:disc("lab-white", p.x, p.y, 2.8) end
  for i = 2, #TRACK do
    local a, b = TRACK[i-1], TRACK[i]
    plan:fill("lab-dark-1", math.floor(math.min(a[1], b[1])) - 1, math.floor(math.min(a[2], b[2])) - 1,
      math.floor(math.max(a[1], b[1])) + 1, math.floor(math.max(a[2], b[2])) + 1)
  end
  plan:disc("lab-dark-2", 0.5, -24.5, 10.5)
  -- The little test rig is out of the way; the demonstration isn't a puzzle gate.
  plan:fill("lab-dark-1", 7, 33, 22, 42)
  plan:wall_line(7, 32, 13, 32)
  plan:wall_line(18, 32, 22, 32)
end

local function ghost(site, location, tint)
  return K.keep(site, rendering.draw_animation({ surface = site.surface, target = location,
    animation = "pd-legend-echo-wait-4", animation_speed = 0.15, tint = tint }), true)
end

local function move(image, x, y, dx, dy)
  if not (image and image.valid) then return end
  image.target = { x, y }
  local moving = math.abs(dx) + math.abs(dy) > 0.015
  local row = 4
  if moving then
    if math.abs(dx) * 2 < math.abs(dy) then row = dy < 0 and 0 or 4
    elseif math.abs(dy) * 2 < math.abs(dx) then row = dx > 0 and 2 or 6
    elseif dx > 0 then row = dy < 0 and 1 or 3
    else row = dy > 0 and 5 or 7 end
  end
  local name = (moving and "pd-legend-echo-run-" or "pd-legend-echo-wait-") .. row
  if image.animation ~= name then
    image.animation, image.animation_speed = name, moving and 0.6 or 0.15
  end
end

local function wire(site, a, b, tint, dash)
  return K.keep(site, K.line(site, a, b, tint, nil, 3, dash), true)
end

local function dial(site, time)
  local origin = pos(0.5, -24.5)
  K.circle(site, origin, 9.5, ICE, nil, false, true)
  for i = 1, 12 do
    local x, y = math.sin(i * math.pi / 6), -math.cos(i * math.pi / 6)
    wire(site, pos(origin.x + x * 8, origin.y + y * 8), pos(origin.x + x * 9.5, origin.y + y * 9.5), GOLD)
  end
  wire(site, origin, pos(-3.5, -27.5), GOLD)
  return wire(site, origin, time and pos(0.5, -32) or pos(7, -21.5), time and MINT or ICE)
end

local function draw(site)
  local d = site.data
  d.hand = dial(site, false)
  for i, p in ipairs({ A, B }) do
    local tint = COLOURS[i]
    K.circle(site, p, 2.2, tint, nil, false, true)
    K.ground_text(site, p, i == 1 and "A" or "B", tint, 2.5, true)
    K.text(site, pos(p.x, p.y - 3.6), msg(i == 1 and "brake" or "points"), tint, 1.1, nil, true)
    wire(site, pos(p.x, p.y - 2.2), pos(p.x, GATES[i] + 1.5), tint, 0.5)
    wire(site, pos(p.x, GATES[i] + 1.5), pos(i == 1 and -2 or 3, GATES[i] + 1.5), tint, 0.5)
    K.ground_text(site, pos(0.5, GATES[i] + 2.7), i == 1 and "A" or "B", tint, 1.6, true)
  end
  K.circle(site, START, 2.5, PURPLE, nil, false, true)
  K.text(site, pos(0.5, 32), msg("ring"), PURPLE, 1.15, nil, true)
  K.text(site, pos(0.5, 43), msg("start"), MINT, 1.05, nil, true)
  K.circle(site, END, 2.5, MINT, nil, false, true)
  K.text(site, pos(6.5, -27.5), msg("pin"), MINT, 1.1, nil, true)
  for i = 2, #TRACK do
    local a, b = TRACK[i-1], TRACK[i]
    wire(site, pos(a[1], a[2]), pos(b[1], b[2]), MINT, 0.6)
  end
  local w = d.weight
  w.image = K.keep(site, rendering.draw_sprite({ surface = site.surface, sprite = "item/iron-gear-wheel",
    target = pos(w.x, w.y), x_scale = 2.4, y_scale = 2.4, tint = GOLD }), true)
  w.ring = K.circle(site, pos(w.x, w.y), 3, GOLD, nil, false, true)
  w.label = K.text(site, pos(w.x, w.y + 3.7), msg("weight"), GOLD, 1, nil, true)
  d.demo = ghost(site, pos(9.5, 39.5), ICE)
  wire(site, pos(9.5, 39.5), pos(15.5, 39.5), ICE, 0.4)
  wire(site, pos(15.5, 39.5), pos(15.5, 35.5), ICE, 0.4)
  K.circle(site, pos(15.5, 35.5), 1.5, ICE, nil, false, true)
  d.shutter = wire(site, pos(14, 32.5), pos(18, 32.5), GOLD)
  d.demo_label = K.text(site, pos(15.5, 41.5), msg("example"), ICE, 0.9, nil, true)
end

function H.built(site)
  site.data = { tapes = {}, takes = {}, gates = {}, retakes = 0,
    weight = { x = TRACK[1][1], y = TRACK[1][2], segment = 1 } }
  draw(site)
end

local function demonstration(d, tick)
  local t = tick % 360
  local back = t > 210
  local s = math.min(10, (back and 360 - t or t) / 12)
  local x, y = 9.5 + math.min(s, 6), 39.5 - math.max(0, s - 6)
  local dir = back and -1 or 1
  move(d.demo, x, y, s < 6 and dir or 0, s >= 6 and s < 10 and -dir or 0)
  local open = s >= 9
  if open ~= d.example then
    d.example = open
    if d.shutter.valid then d.shutter.visible = not open end
    if d.demo_label.valid then d.demo_label.text = msg(open and "example-open" or "example") end
  end
end

local function crossing(a, b)
  return a and b and a.y >= GATES[1] + 0.5 and b.y < GATES[1] + 0.5
end

-- A stationary stretch costs two points regardless of its duration. Keep the
-- duration: this is a replay of a walk (including wrong turns), not a straight
-- line from the entrance to a switch. Never bridge a teleport with a recording.
local function sample(take, at, now, open)
  local last = take[#take]
  local age = now - take.start
  if age > TAKE_LIMIT or (last and not near(at, last, 6)) then return false end
  local forward = crossing(last, at)
  if forward or crossing(at, last) then
    -- Keep both edges of even a tiny step back and forth. crossed authorises
    -- a B stamp; playback checks every forward crossing, including old takes.
    if forward then
      if not open or math.abs(at.x - 0.5) > 3 then return false end
      take.crossed = #take + 1
    end
    take[#take + 1] = { x = at.x, y = at.y, t = age }
  elseif last and near(at, last, 0.02) and #take > 1 and near(last, take[#take-1], 0.02) then
    last.t = age
  elseif not last or last.t ~= age or not near(at, last, 0.02) then
    take[#take + 1] = { x = at.x, y = at.y, t = age }
  end
  return true
end

local function arm(d, p, now)
  d.takes[p.index] = { start = now }
  sample(d.takes[p.index], p.physical_position, now, false)
  d.start = d.start or now
end

local function play(tape, now, can_pass)
  if not tape then return false end
  if tape.held then return true end
  local points = tape.points
  local t = now - tape.start
  local i = tape.i
  if tape.waiting and not can_pass then
    tape.start = now - points[i].t
    return false
  end
  tape.waiting = nil
  while points[i+1] and t >= points[i+1].t do
    -- B can be recorded with a living partner on A. If that partner goes
    -- away, the projection waits at the actual gate until someone holds A.
    if not can_pass and crossing(points[i], points[i+1]) then
      tape.start = now - points[i].t
      move(tape.image, points[i].x, points[i].y, 0, 0)
      tape.i, tape.waiting = i, true
      return false
    end
    i = i+1
  end
  tape.i = i
  local a, b = points[i], points[i+1]
  if b and (can_pass or not crossing(a, b)) then
    local f = (t - a.t) / math.max(1, b.t - a.t)
    move(tape.image, a.x + (b.x-a.x)*f, a.y + (b.y-a.y)*f, b.x-a.x, b.y-a.y)
  else
    move(tape.image, a.x, a.y, 0, 0)
    tape.held = not b
  end
  return tape.held
end

local function unlock(site, i)
  local d = site.data
  if d.gates[i] then return end
  d.gates[i] = true
  K.destroy_list(site, "lock-" .. i)
  K.effect(site, "spark-explosion", pos(0.5, GATES[i] + 0.5))
  K.say(site, msg("unlocked", i == 1 and "A" or "B"))
end

-- Explain the first unmet condition on the weight, not in repeated chat.
local function reason(d)
  if not d.brake then return "need-a" end
  if d.weight.segment >= 2 and not d.points then return d.switched and "need-echo" or "need-b" end
end

local function indicate(w, key)
  if w.indication == key then return end
  w.indication = key
  if w.label.valid then w.label.text = msg(key) end
end

local function push(site, ctx)
  local d, w = site.data, site.data.weight
  local why = reason(d)
  if why or w.docked then indicate(w, why or "pin-ready"); return end
  local driver
  for _, p in ipairs(ctx.players) do
    if not p.vehicle and near(p.pos, w, 3) then driver = p.player; break end
  end
  if not driver then indicate(w, "weight"); return end
  local goal = TRACK[w.segment+1]
  local dx, dy = goal[1]-w.x, goal[2]-w.y
  local len = math.sqrt(dx*dx + dy*dy)
  if len <= 0.4 then
    w.x, w.y, w.segment = goal[1], goal[2], w.segment+1
    if w.segment == #TRACK then w.docked = true; K.say(site, msg("docked")) end
  else
    w.x, w.y = w.x + dx*0.4/len, w.y + dy*0.4/len
  end
  indicate(w, reason(d) or (w.docked and "pin-ready" or "moving"))
  if w.image.valid then w.image.target, w.image.orientation = { w.x, w.y }, ctx.tick%120/120 end
  if w.ring.valid then w.ring.target = { w.x, w.y } end
  if w.label.valid then w.label.target = { w.x, w.y+3.7 } end
end

-- A click between two hall ticks must not release the pin on a stale live
-- contact. Only a tick (now supplied) may advance a tape or record movement.
local function contacts(d, players, now)
  local present, a, b, operators = now and {}, false, false, 0
  for _, p in ipairs(players) do
    if not p.vehicle then
      operators = operators + 1
      if near(p.pos, A, 2.2) then a = true end
      if near(p.pos, B, 2.2) then b = true end
      if now then
        local id = p.player.index
        present[id] = true
        if not d.takes[id] and near(p.pos, START, 2.5) then arm(d, p.player, now) end
        local take = d.takes[id]
        if take and not sample(take, p.pos, now, d.gates[1]) then
          d.takes[id] = nil
          p.player.print(msg("expired"))
        end
      end
    end
  end
  if now then
    for id in pairs(d.takes) do if not present[id] then d.takes[id] = nil end end
    play(d.tapes[1], now, true)
  end
  local echo_a = d.tapes[1] and d.tapes[1].held
  d.brake = echo_a or (operators > 1 and a)
  if now then play(d.tapes[2], now, d.brake) end
  local echo_b = d.tapes[2] and d.tapes[2].held
  d.switched = echo_b or (operators > 1 and b)
  d.points = d.brake and d.switched and (echo_a or echo_b) or false
end

function H.tick(site, ctx)
  local d = site.data
  if d.demo then demonstration(d, ctx.tick) end
  contacts(d, ctx.players, ctx.tick)
  if d.brake then unlock(site, 1) end
  if d.points then unlock(site, 2) end
  push(site, ctx)
end

function H.at_ring(player) return near(player.physical_position, START, 2.5) end

-- The two crosswalls are the only permanent entities in this part of the
-- course. Check the whole route (including A), not just the door colliders:
-- dropped items, disconnected bodies and corpses need not block placement.
local function wall(e, site, y)
  return e.valid and e.surface_index == site.surface and e.name == C.WALL
    and e.force.name == C.FORCE and not e.minable_flag and not e.destructible
    and e.position.y == y + 0.5
end

function H.empty(site)
  local surface = K.surface(site)
  if not surface then return false end
  for _, e in pairs(surface.find_entities({{-24.95,-35.95},{25.95,31.95}})) do
    if not (wall(e,site,GATES[1]) or wall(e,site,GATES[2])) then return false end
  end
  return true
end

-- Stage a complete set in the *new* attempt. Do not compact, open or
-- otherwise change the old lists on refusal, even if the last placement fails.
function H.rebuild(site, previous)
  if not H.empty(site) then return false end
  local surface, needed, placed = K.surface(site), {}, {}
  site.lists = {}
  for i,y in ipairs(GATES) do
    local key, existing = "lock-" .. i, {}
    for _, e in ipairs(previous and previous.lists and previous.lists[key] or {}) do
      if wall(e,site,y) then existing[e.position.x] = e end
    end
    local list = {}
    site.lists[key] = list
    for x = -2, 2 do
      local at = pos(x+0.5, y+0.5)
      if existing[at.x] then list[#list+1] = existing[at.x]
      elseif surface.can_place_entity({ name = C.WALL, position = at, force = C.FORCE }) then
        needed[#needed+1] = { at = at, list = list }
      else return false end
    end
  end
  for _, row in ipairs(needed) do
    local e = K.place(site, C.WALL, row.at.x, row.at.y, { force = "legend", invincible = true, locked = true })
    if not e then
      for _, made in ipairs(placed) do if made.valid then made.destroy() end end
      return false
    end
    row.list[#row.list+1], placed[#placed+1] = e, e
  end
  return true
end

function H.cancel(site)
  for i,y in ipairs(GATES) do
    for _, e in ipairs(site.lists and site.lists["lock-"..i] or {}) do
      if wall(e,site,y) and math.abs(e.position.x-0.5)<=2 then e.destroy() end
    end
  end
end

local function back(site, player)
  local at = K.surface(site).find_non_colliding_position(player.character.name, START, 2, 0.25)
  if not at or not player.teleport(at) then player.print({ "pd-expedition.blocked" }); return false end
  arm(site.data, player, K.now(site))
  return true
end

function H.mural(site)
  dial(site, true)
  K.text(site, pos(0.5, -16), msg("home"), MINT, 1.4, nil, true)
  K.text(site, pos(0.5, 35.5), msg("again"), ICE, 1.3, nil, true)
end

function H.solved(site)
  -- Do not retain or publish private paths between attempts.
  site.data = {}
  H.mural(site)
end

local function finish(site, player)
  local ticks = K.now(site) - site.data.start
  if site.training then site.finished, site.elapsed = player, ticks; return end
  local faster = site.record and ticks < site.record.ticks
  if not site.record or faster then
    site.record = { name = player.name ~= "" and player.name or msg("engineer"), ticks = ticks }
  end
  local result = msg(faster and "faster" or "time", K.clock(ticks))
  site.result = site.data.retakes == 0 and { "", result, " ", msg("clean") } or result
  K.say(site, site.result)
  K.solve(site, player)
end

function H.action(site, player, action, kit)
  if site.state == "solved" then return end
  local at, id, d, now = player.physical_position, player.index, site.data, K.now(site)
  local players = (kit or K).players
  if action == "back" then
    if back(site, player) then contacts(d, players(site)) end
    return
  end
  if action == "release" then
    if d.start and d.weight.docked and near(at, END, 2.5) then
      contacts(d, players(site))
      if d.points then finish(site, player) else player.print(msg(reason(d))) end
    end
    return
  end
  local i = action == "stamp-a" and 1 or action == "stamp-b" and 2
  local take = d.takes[id]
  if not (i and take and near(at, i == 1 and A or B, 2.2)) then return end
  if not sample(take, at, now, d.gates[1]) then
    d.takes[id] = nil
    player.print(msg("expired"))
    return
  end
  if i == 2 and not take.crossed then player.print(msg("through")); return end
  if not back(site, player) then return end
  local old = d.tapes[i]
  if old and d.retakes then d.retakes = d.retakes + 1 end
  local image = old and old.image.valid and old.image or ghost(site, START, COLOURS[i])
  image.target = START
  d.tapes[i] = { points = take, image = image, start = now, i = 1 }
  contacts(d, players(site))
  K.effect(site, "spark-explosion", START)
  K.say(site, msg("saved", i == 1 and "A" or "B"))
  if not site.replaying then K.fact(site, "rewind", player) end
end

local function contact(tape, held, now)
  if tape and tape.held then return msg("echo") end
  if held then return msg("partner") end
  if tape and tape.waiting then return msg("wait-a") end
  if tape then
    local points = tape.points
    return K.clock(tape.start + points[#points].t - now)
  end
  return "–"
end

function H.hud(site, player, flow, kit)
  local d, at = site.data, player.physical_position
  local take = d.takes[player.index]
  local now = K.now(site)
  local hint = msg("status", contact(d.tapes[1], d.brake, now), contact(d.tapes[2], d.switched, now), K.clock(now - (d.start or now)))
  local action, caption = "back", msg("back")
  if d.weight.docked and d.points and near(at, END, 2.5) then action, caption = "release", msg("release")
  elseif take and near(at, A, 2.2) then action, caption = "stamp-a", msg(d.tapes[1] and "replace" or "stamp", "A")
  elseif take and near(at, B, 2.2) then action, caption = "stamp-b", msg(d.tapes[2] and "replace" or "stamp", "B")
  elseif near(at, START, 2.5) then action = nil end
  if take then hint = { "", hint, " · ", msg("record-left", K.clock(TAKE_LIMIT - (now - take.start))) } end
  local why = reason(d) or d.weight.indication or "weight"
  (kit or K).station(flow, hint, action, caption, { "", msg(why), "\n", msg("brief") })
end

function H.sleep(site)
  site.data.takes = {}
  contacts(site.data, {})
end

return H
