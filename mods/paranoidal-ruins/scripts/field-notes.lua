-- Three optional field instruments. No new entities, rewards, terrain edits,
-- repeated scans of templates, or requests for chunks. One memory per team and
-- family; a signal is not a discovery, a map tag or an admission requirement.
local C = require("legendary.config")
local K = require("legendary.kit")
local album = require("scripts.album")
local N = {}
local ORDER = { "frozen", "oilfield", "director", "reactor", "forge", "observatory" }
-- Passive field marks share a worksite's equipment, never the active pads,
-- their spawn preference or a second per-tick instrument registration.
local LINK = { pump = "oilfield", span = "reactor", iron = "forge", alarm = "observatory" }
local FAMILIES = {
  frozen = { "pd-shed-lab", "pd-field-lab", "pd-lamp-store", "researchStation", "labChain" },
  oilfield = { "pd-oil-depot", "pd-homemade-generator", "pd-wind-relay", "oilPumpjack", "oilRefinery", "smallOilSetup" },
  director = { "pd-sorting-hall", "pd-refine-workshop", "pd-bronze-workshop", "pd-ingot-cache", "carBelt" },
}
local TARGET = {}
for kind, names in pairs(FAMILIES) do for _, name in ipairs(names) do TARGET[name] = kind end end
local function msg(key, ...) return { "pd-field." .. key, ... } end
local ICE, GREEN, GOLD = { 0.51, 0.88, 1 }, { 0.56, 1, 0.56 }, { 1, 0.74, 0.17 }
local function gps(note) return string.format("[gps=%d,%d,nauvis]", math.floor(note.a.x), math.floor(note.a.y)) end

local function draw(note, force)
  local function ring(at, text)
    local circle = rendering.draw_circle({ surface = note.surface, forces = { force }, target = at,
      radius = 1.8, width = 4, color = ICE, filled = false, draw_on_ground = true })
    local label = rendering.draw_text({ surface = note.surface, forces = { force }, target = { at.x, at.y-2.7 },
      text = text, color = ICE, scale = 1.05, alignment = "center" })
    note.renders[#note.renders+1] = circle
    note.renders[#note.renders+1] = label
    return label
  end
  note.renders = {}
  note.label = ring(note.a, msg(note.kind))
  if note.b then
    ring(note.b, msg(note.kind .. "-b"))
    note.renders[#note.renders+1] = rendering.draw_line({ surface = note.surface, forces = { force },
      from = note.a, to = note.b, width = 2, color = ICE, dash_length = 0.4, gap_length = 0.7 })
  end
end

local function clear(note)
  K.clear_renders(note)
  if note.echo and note.echo.valid then note.echo.destroy() end
  note.echo, note.label = nil, nil
end

local function activity(L)
  L.instruments = false
  for _, notes in pairs(L.notes or {}) do
    for _, note in pairs(notes) do if not note.tuned then L.instruments = true; return end end
  end
end

function N.lesson(force, kind)
  local L = storage.legend
  local traces = L and L.traces and L.traces[force.index]
  if traces and traces[kind] then return msg("link-" .. kind) end
  return album.lesson(force, kind)
end

function N.discover(player, ruin)
  local kind = TARGET[ruin.name:gsub("%d+$", "")]
  local work = ruin.work
  local link = work and LINK[work.scene]
  local L, force = storage.legend, player.force
  if not (L and (kind or link) and C.enabled() and C.setting("current-ruin-set") == "paranoidal") then return end
  local surface = game.get_surface(ruin.surface)
  if not surface or surface.name ~= "nauvis" then return end
  if link then
    local point = work.point
    if not (point and point.valid and point.surface_index == ruin.surface
        and (point.force == game.forces.neutral or point.force == force)) then return end
    L.traces = L.traces or {}
    local traces = L.traces[force.index] or {}
    if traces[link] then return end
    traces[link] = { kind = link, surface = ruin.surface, a = point.position, tuned = game.tick }
    L.traces[force.index] = traces
    if C.setting("pd-ruins-discovery-messages") then force.print(N.lesson(force, link)) end
    return
  end
  L.notes = L.notes or {}
  local notes = L.notes[force.index] or {}
  if notes[kind] then return end
  -- A short stretch of open ground on the side the explorer came from.
  local sign = player.physical_position.y < ruin.y and -1 or 1
  local function spot(dx)
    return surface.find_non_colliding_position(player.character.name,
      { ruin.x + dx, ruin.y + sign*(ruin.half + 3) }, 3, 0.5, true)
  end
  local a = spot(-5)
  local b = kind ~= "director" and spot(5) or nil
  if not a or kind ~= "director" and (not b or K.dist(a,b) < 4) then return end
  local note = { kind = kind, surface = ruin.surface, a = a, b = b }
  notes[kind], L.notes[force.index], L.instruments = note, notes, true
  draw(note, force)
  if C.setting("pd-ruins-discovery-messages") then player.print(msg("found", msg(kind), gps(note))) end
end

local function visible(home, force)
  if home.found and home.found[force.index] then return true end
  local surface = game.get_surface(home.surface)
  return surface and force.is_chunk_charted(surface, { math.floor(home.x / 32), math.floor(home.y / 32) })
end

-- A single pass per explicit request, regardless of how many marks the team
-- has picked up. Existence may settle an old instrument's preference, but is
-- never a licence to report another force's uncharted entrance.
local function bearings(requests, force)
  local answers = {}
  if not next(requests) then return answers end
  for _, home in pairs(storage.legend.sites) do
    local note = requests[home.kind]
    if note and home.portal and not home.forced and home.surface == note.surface
      and home.state == "dormant" and not home.unavailable then
      local row = answers[home.kind] or {}
      answers[home.kind] = row
      row.exists = row.exists or home.id
      local distance = K.dist(home, note.a)
      if (not row.range or distance < row.range) and visible(home, force) then
        row.home, row.range = home, distance
      end
    end
  end
  return answers
end

local function report(note, answer, just_tuned)
  local name = { "pd-legendary-name." .. note.kind }
  if not note.tuned then return msg("found", msg(note.kind), gps(note)) end
  if not (answer and answer.home) then
    return msg(just_tuned and "tuned-quiet" or "quiet", name, gps(note))
  end
  local home, range = answer.home, answer.range
  local dx, dy = home.x-note.a.x, home.y-note.a.y
  local dir = (math.abs(dy) < math.abs(dx)*0.4 and "" or dy < 0 and "n" or "s")
    .. (math.abs(dx) < math.abs(dy)*0.4 and "" or dx < 0 and "w" or "e")
  return msg("bearing", name, gps(note), msg(dir), math.floor(range/32+0.5))
end

function N.report(player)
  local L, force = storage.legend, player.force
  if not L then return end
  local notes = L.notes and L.notes[force.index] or {}
  local traces = L.traces and L.traces[force.index] or {}
  local requests = {}
  for _, kind in ipairs(ORDER) do
    local note = notes[kind]
    requests[kind] = note and note.tuned and note or traces[kind]
  end
  local answers = bearings(requests, force)
  for _, kind in ipairs(ORDER) do
    local note = notes[kind]
    if note and not note.tuned then player.print(report(note)) end
    if requests[kind] then
      local line = report(requests[kind], answers[kind])
      local lesson = N.lesson(force, kind)
      player.print(lesson and { "", lesson, "\n", line } or line)
    end
  end
end

local function accept(note, force)
  note.tuned = game.tick
  local answer = bearings({ [note.kind] = note }, force)[note.kind]
  note.answered = answer and answer.exists
  clear(note)
  rendering.draw_circle({ surface = note.surface, forces = {force}, target = note.a,
    radius = 2, color = GREEN, width = 5, time_to_live = 180, filled = false })
  if C.setting("pd-ruins-discovery-messages") then force.print(report(note, answer, true)) end
  activity(storage.legend)
end

local function touch(note, force, players, tick)
  local a, b, near = false, false, false
  for _, p in ipairs(players) do
    if p.character and p.character.valid and not p.physical_vehicle and p.physical_surface_index == note.surface then
      local here = p.physical_position
      local distance = K.dist(here, note.a)
      near = near or distance < 40
      a = a or distance <= 1.8
      b = b or note.b and K.dist(here, note.b) <= 1.8
    end
  end
  if note.kind == "director" then
    -- Step onto the inspection pad on X. Camping it cannot select a batch.
    local reject = math.floor(tick/150)%2 == 1
    if a and not note.occupied and reject and note.reject then accept(note, force); return end
    note.occupied = a
    if near and note.label.valid and reject ~= note.reject then
      note.reject = reject
      note.label.color, note.label.text = reject and GOLD or ICE, msg(reject and "reject" or "pass")
    end
  elseif note.kind == "frozen" then
    if a and not note.echo then
      note.echo = rendering.draw_animation({ surface = note.surface, forces = {force}, target = note.a,
        animation = "pd-legend-echo-wait-2", tint = ICE, animation_speed = 0.15 })
      if note.label.valid then note.label.text = msg("held") end
    end
    if b and note.echo then accept(note, force) end
  else
    if a then note.hot = tick+720 end
    if b and note.hot and tick <= note.hot then accept(note, force); return end
    if note.hot and note.label.valid then
      if tick > note.hot then note.hot = nil; note.label.text = msg("oilfield")
      elseif near then note.label.text = msg("purge", K.clock(note.hot-tick)) end
    end
  end
end

function N.tick(tick)
  local L = storage.legend
  if not (L and L.instruments and tick % 15 == 0) then return end
  for id, notes in pairs(L.notes) do
    local force = game.forces[id]
    if force then
      local players = force.connected_players
      if #players > 0 then
        for _, note in pairs(notes) do if not note.tuned then touch(note, force, players, tick) end end
      end
    end
  end
end

-- Only break ties between already eligible, unplaced kinds. A bearing never
-- forces a chunk, resets the reserve, bypasses distance, or turns a demo real.
function N.preferred(L, candidates)
  if not L.notes then return end
  local chosen, earliest
  for _, kind in ipairs(candidates) do
    for _, notes in pairs(L.notes or {}) do
      local note = notes[kind.name]
      if note and note.tuned and not note.answered and (not earliest or note.tuned < earliest) then
        chosen, earliest = kind, note.tuned
      end
    end
  end
  return chosen
end

function N.answer(home)
  if home.forced then return end
  for id, notes in pairs(storage.legend.notes or {}) do
    local note, force = notes[home.kind], game.forces[id]
    if note and note.tuned and note.surface == home.surface and not note.answered and force then
      note.answered = home.id
      if C.setting("pd-ruins-discovery-messages") and visible(home, force) then
        force.print(report(note, { home = home, range = K.dist(home, note.a) }))
      end
    end
  end
end

function N.merge(from, force)
  local L = storage.legend
  if L and L.traces and L.traces[from] then
    local keep = L.traces[force.index] or {}
    for kind, trace in pairs(L.traces[from]) do
      if not keep[kind] or trace.tuned < keep[kind].tuned then keep[kind] = trace end
    end
    L.traces[from], L.traces[force.index] = nil, keep
  end
  local old = L and L.notes and L.notes[from]
  if not old then return end
  local dest = L.notes[force.index] or {}
  for kind, note in pairs(old) do
    clear(note)
    if not dest[kind] or note.tuned and not dest[kind].tuned then
      if dest[kind] then clear(dest[kind]) end
      dest[kind] = note
      if not note.tuned then
        note.reject, note.occupied, note.hot = nil, nil, nil
        draw(note, force)
      end
    end
  end
  L.notes[from], L.notes[force.index] = nil, dest
  activity(L)
end

function N.remove(surface, chunks)
  local L = storage.legend
  if not (L and (L.notes or L.traces)) then return end
  local function gone(p)
    if not p then return false end
    for _, chunk in pairs(chunks) do
      if chunk.x == math.floor(p.x/32) and chunk.y == math.floor(p.y/32) then return true end
    end
    return false
  end
  for _, traces in pairs(L.traces or {}) do
    for kind, trace in pairs(traces) do
      if trace.surface == surface and (not chunks or gone(trace.a)) then traces[kind] = nil end
    end
  end
  for _, notes in pairs(L.notes or {}) do
    for kind, note in pairs(notes) do
      if note.surface == surface and (not chunks or not note.tuned and (gone(note.a) or gone(note.b))) then
        clear(note)
        notes[kind] = nil
      end
    end
  end
  activity(L)
end

return N
