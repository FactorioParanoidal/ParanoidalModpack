local V = require("runtime.vectors")
local R = {}
local names = {long = "bob-long-inserters-1", long2 = "bob-long-inserters-2", more = "bob-more-inserters-1",
  more2 = "bob-more-inserters-2", near = "bob-near-inserters"}
R.relevant = {}
for _, name in pairs(names) do R.relevant[name] = true end
local function unlocked(techs, name)
  local tech = techs[name]
  return tech ~= nil and tech.researched
end
function R.read(force, techs, more2)
  techs = techs or force.technologies
  if more2 == nil then more2 = unlocked(techs, names.more2) end
  local t = {long = unlocked(techs, names.long), long2 = unlocked(techs, names.long2),
    more = unlocked(techs, names.more), more2 = more2, near = unlocked(techs, names.near)}
  t.full = t.long and t.long2 and t.more and t.more2 and t.near
  return t
end
local function full(techs)
  return unlocked(techs, names.more2) and unlocked(techs, names.long2) and unlocked(techs, names.more)
    and unlocked(techs, names.long) and unlocked(techs, names.near)
end
local abs, min, max = math.abs, math.min, math.max
function R.direction(x, y, t)
  local ax, ay = abs(x), abs(y)
  if ax == 0 or ay == 0 then return true end
  if ax == ay then return t.more end
  return t.more2
end
function R.allowed(x, y, t)
  local r = max(abs(x), abs(y))
  return (r <= 1 or r == 2 and t.long or r == 3 and t.long2) and R.direction(x, y, t)
end
local function sign(n) return n < 0 and -1 or n > 0 and 1 or 0 end
local function clamp(pos, t, vertical)
  local x, y = pos.x, pos.y
  if R.allowed(x, y, t) then return pos end
  local limit = t.long2 and 3 or 2
  x, y = sign(x) * min(abs(x), limit), sign(y) * min(abs(y), limit)
  if not R.allowed(x, y, t) then
    -- Preserve the dominant axis; facing breaks a diagonal tie. The old
    -- stepwise reduction first discarded the minor axis, then reduced reach.
    if abs(y) > abs(x) or abs(y) == abs(x) and vertical then x = 0 else y = 0 end
    if not R.allowed(x, y, t) then x, y = sign(x), sign(y) end
  end
  return {x = x, y = y}
end
local function far(tile, delta) return delta == 0 or tile * delta > 0 end
function R.limit(pickup, drop, offset, t, vertical)
  if t.full then return pickup, drop, offset end
  local p, d = clamp(pickup, t, vertical), clamp(drop, t, vertical)
  if d ~= drop then offset = V.redirect(drop, offset, d) end
  if not t.near and not (far(d.x, offset.x) and far(d.y, offset.y)) then offset = V.range(d, V.step) end
  return p, d, offset
end

-- Same storage keys as the legacy sweep. Do not initialize anything in on_load.
local function state()
  local s = storage.bob_enforce
  if not s then
    s = {list = {}, ids = {}, set = {}, pos = 1, pending = {}}
    storage.bob_enforce = s
  end
  s.grand = s.grand or {}
  s.reach = nil
  return s
end
local function kept(s, entity)
  local id = entity.unit_number
  return id and s and s.grand and s.grand[id]
end
local function preserve(s, entity)
  local id = entity.unit_number
  if not id then return end
  s.grand[id] = true
  local registrations = s.kept_registrations or {}
  s.kept_registrations = registrations
  local number = script.register_on_object_destroyed(entity)
  registrations[number] = id
end
local function tech_table(force, cache)
  local index = force.index
  local t = cache[index]
  if not t then t = R.read(force); cache[index] = t end
  return t
end
local function eligible(entity, name)
  local shape = V.editable(entity, name)
  if shape and not shape.skip then return shape end
end
-- First return: true for fully unlocked, false to keep tracking, nil to ignore.
-- Second return: illegal configuration (dry) or correction event dispatched.
local function enforce(entity, cache, dry, name)
  local shape = eligible(entity, name)
  if not shape then return end
  local force = entity.force
  local t, techs, more2
  if cache then
    t = tech_table(force, cache)
  else
    techs = force.technologies
    more2 = unlocked(techs, names.more2)
    if more2 then t = R.read(force, techs, more2) end
  end
  if t and t.full then return true end
  local p, d, o, vertical = V.for_research(entity, shape)
  if not p then return false, false end
  t = t or R.read(force, techs, more2)
  local pickup, drop, offset = R.limit(p, d, o, t, vertical)
  local changed = pickup.x ~= p.x or pickup.y ~= p.y or drop.x ~= d.x or drop.y ~= d.y
    or abs(offset.x - o.x) >= 0.01 or abs(offset.y - o.y) >= 0.01
  if changed and not dry then V.set(entity, shape, pickup, V.combine(drop, offset)) end
  return false, changed
end

local period = 2
local ticking, sweeping = false, false
local tick, sweep, last_sweep
function R.subscribe()
  local s = storage.bob_enforce
  local pending = not (s and s.filled) or s.pending[1] ~= nil
  local active = not pending and s.list[1] ~= nil
  if ticking ~= pending then
    ticking = pending
    script.on_event(defines.events.on_tick, pending and tick or nil)
  end
  if sweeping ~= active then
    sweeping = active
    script.on_nth_tick(period, active and sweep or nil)
  end
end
local function track(s, entity)
  local id = entity.unit_number
  if not id or s.set[id] then return end
  local n = #s.list + 1
  s.list[n], s.ids[n], s.set[id] = entity, id, true
  if n == 1 then R.subscribe() end
end
local function apply(entity, cache, pasted)
  local name = V.name(entity)
  if not name then return false end
  local s = storage.bob_enforce or state()
  if kept(s, entity) then
    if not pasted then return false end
    s.grand[entity.unit_number] = nil
  end
  -- No listeners run between identifying the inserter and checking its current blacklist entry.
  local status, changed = enforce(entity, cache, false, name)
  if status == false and entity.valid and entity.type == "inserter" then track(s, entity) end
  return changed == true
end
function R.apply(entity, cache) return apply(entity, cache, false) end
function R.fill()
  local s = state()
  if s.filled then return end
  s.filled = true
  local cache, forces = {}, {}
  for _, force in pairs(game.forces) do
    if not tech_table(force, cache).full then forces[#forces + 1] = force end
  end
  if not forces[1] then return end
  for _, surface in pairs(game.surfaces) do
    for _, entity in pairs(surface.find_entities_filtered{type = "inserter", force = forces}) do
      local status, exceeds = enforce(entity, cache, true)
      if status == false then
        if exceeds then preserve(s, entity) else track(s, entity) end
      end
    end
  end
end
local function queue(event)
  local entity = event.entity
  if not eligible(entity) or kept(storage.bob_enforce, entity) or full(entity.force.technologies) then return end
  local s = state()
  local id = entity.unit_number
  if id then
    -- One next-tick read observes the final state of every same-tick overlay on this unit.
    if s.overlay_tick ~= event.tick then s.overlay_tick, s.overlay_units = event.tick, {} end
    if s.overlay_units[id] then return end
    s.overlay_units[id] = true
  end
  local pending = s.pending
  pending[#pending + 1] = {tick = event.tick, entity = entity}
  if #pending == 1 then R.subscribe() end
end
local function legacy_area(p, cache)
  local surface, force = game.surfaces[p.surface], game.forces[p.force]
  if not (surface and force) or tech_table(force, cache).full then return cache end
  for _, entity in pairs(surface.find_entities_filtered{area = p.area, type = "inserter", force = force}) do
    if R.apply(entity, cache) then cache = {} end
  end
  return cache
end
local function step(now)
  local s = storage.bob_enforce
  if last_sweep == now or not s.list[1] then return end
  last_sweep = now
  local list, ids = s.list, s.ids
  local pos = s.pos <= #list and s.pos or 1
  local entity, id = list[pos], ids[pos]
  if entity.valid and not (s.grand and s.grand[id]) and enforce(entity) == false and entity.valid then
    s.pos = pos + 1
  else
    local n = #list -- synchronous listeners can append while enforcing
    s.set[id] = nil
    list[pos], ids[pos] = list[n], ids[n]
    list[n], ids[n] = nil, nil
    s.pos = n == 1 and 1 or pos
  end
end
sweep = function(event)
  step(event.tick)
  if not storage.bob_enforce.list[1] then R.subscribe() end
end
tick = function(event)
  local s = storage.bob_enforce
  if not (s and s.filled) then R.fill(); s = storage.bob_enforce end
  local pending = s.pending
  if pending[1] then
    s.pending = {} -- detach before invoking synchronous listeners
    if s.overlay_tick and s.overlay_tick < event.tick then s.overlay_tick, s.overlay_units = nil, nil end
    local cache = {}
    for _, p in ipairs(pending) do
      if p.tick >= event.tick then s.pending[#s.pending + 1] = p
      elseif p.area then cache = legacy_area(p, cache)
      elseif R.apply(p.entity, cache) then cache = {} end
    end
  end
  if event.tick % period == 0 then step(event.tick) end
  R.subscribe()
end

local events = defines.events
R.filters = {{filter = "type", type = "inserter"}, {filter = "ghost_type", type = "inserter"}}
local function built(event) R.apply(event.entity) end
script.on_event(events.on_robot_built_entity, built, R.filters)
script.on_event(events.script_raised_built, built, R.filters)
script.on_event(events.script_raised_revive, built, R.filters)
script.on_event(events.on_entity_cloned, function(event)
  local src, dst = event.source, event.destination
  local s = storage.bob_enforce
  if V.name(src) and V.name(dst) and kept(s, src) then preserve(s, dst) else R.apply(dst) end
end, {{filter = "type", type = "inserter"}})
script.on_event(events.on_object_destroyed, function(event)
  local s = storage.bob_enforce
  local registrations = s and s.kept_registrations
  local id = registrations and registrations[event.registration_number]
  if id then s.grand[id], registrations[event.registration_number] = nil, nil end
end)
script.on_event(events.on_entity_settings_pasted, function(event)
  apply(event.destination, nil, true)
end)
script.on_event(events.on_blueprint_settings_pasted, queue)
return R
