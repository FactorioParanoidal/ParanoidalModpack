-- Life of the citadel: waiting for the evolution, the search for its place, growth by one module
-- per interval, ruined modules, loss of the core (a pause, then a new core in the farthest
-- foundry module), the shield stage, the acceleration stage and the final defeat.
local S = require("lib.shared")
local U = require("script.util")
local M = require("script.modules")
local B = require("script.builder")
local frontier = require("script.frontier")
local P = require("script.production")
local Q = require("script.squads")
local I = require("script.intel")
local UP = require("script.upgrades")
local SUP = require("script.support")
local bus = require("script.bus")
local state = require("script.state")
local forces = require("script.forces")
local E = S.entity

local C = {}

local LATE_START = 36000          -- a save already past the threshold: the citadel comes 10 min later
local SITE_WAIT = 120             -- heartbeats to wait for the generation of a candidate chunk
local BLOCK_TICKS = 108000        -- a chunk that cannot be built on is not tried again for 30 min
local WATER_MAX = 256             -- water tiles a chunk may have (they are paved over)
local GROWTH_RETRY = 600
local MAX_BUILD_FAILS = 3

function C.evolution(c)
  local enemy = game.forces.enemy
  local surface = state.surface(c)
  if not (enemy and surface) then return 0 end
  return enemy.get_evolution_factor(surface)
end

-- A surface in peaceful mode (the map creation checkbox, a script or a command) or a map generated without enemy bases
-- (enemy-base size "none", e.g. the preset "Paranoidal: no enemies") is a peaceful map: the citadel neither warns nor
-- comes there, and one that is already there leaves (heartbeat).
function C.peaceful(c)
  local surface = state.surface(c)
  if surface and surface.peaceful_mode then return true end
  local controls = surface and surface.map_gen_settings.autoplace_controls
  local enemy_base = controls and controls["enemy-base"]
  return enemy_base ~= nil and enemy_base.size == 0
end

local function no_enemies(c)
  local surface = state.surface(c)
  return surface and surface.no_enemies_mode
end

---------------------------------------------------------------------------------------------------
-- Start.
---------------------------------------------------------------------------------------------------
function C.init()
  local c = state.new()
  forces.ensure()
  state.read_settings()
  local cfg = state.cfg
  if cfg.enabled and not no_enemies(c) and not C.peaceful(c) and C.evolution(c) >= cfg.evolution then
    c.phase = "warned"
    c.spawn_tick = game.tick + LATE_START
    c.late_message = true
  end
  return c
end

local function check_evolution(c, cfg)
  if no_enemies(c) or C.peaceful(c) then return end
  if c.late_message then
    c.late_message = nil
    if c.spawn_tick and c.spawn_tick > game.tick then
      forces.print(cfg, {"replicator-message.late-start", math.ceil((c.spawn_tick - game.tick) / 3600)})
    end
  end
  local evo = C.evolution(c)
  if c.phase == "dormant" and evo >= cfg.warning then
    c.phase = "warned"
    forces.print(cfg, {"replicator-message.warning"})
  end
  if evo >= cfg.evolution and (not c.spawn_tick or game.tick >= c.spawn_tick) then
    c.phase = "siting"
    c.site = {attempt = 0}
  end
end

---------------------------------------------------------------------------------------------------
-- Modules.
---------------------------------------------------------------------------------------------------
local function add_module(c, cx, cy, module_type)
  local k = U.key(cx, cy)
  local m = {key = k, x = cx, y = cy, type = module_type, built = false, ruined = false, keys = {}, nkeys = 0,
    born = game.tick}
  c.modules[k] = m
  c.order[#c.order + 1] = k
  frontier.added(c, m)
  if c.radar_keys and module_type == "radar" then c.radar_keys[#c.radar_keys + 1] = k end
  c.count = #c.order
  local b = c.bbox
  if not b then
    c.bbox = {cx, cy, cx, cy}
  else
    b[1], b[2], b[3], b[4] = math.min(b[1], cx), math.min(b[2], cy), math.max(b[3], cx), math.max(b[4], cy)
  end
  return m
end

local function usable(m)
  return m and m.built and not m.ruined
end

local function core_down(c)
  local core = c.core_key and c.modules[c.core_key]
  if usable(core) then
    for _, e in pairs(core.keys) do
      if forces.key(c, core, e) and e.name == E.core then return false end
    end
  end
  return true
end

--- Reveals the core chunk to every player force and marks it on their maps. Charting takes a few
--- ticks, so the tags are retried on the heartbeat until they stick (at most TAG_TRIES looks).
local TAG_TRIES = 30
local function chart_tags(c, surface, position)
  c.tag_tries = c.tag_tries or 0
  if c.tag_tries == 0 then
    local area = {{position.x - 48, position.y - 48}, {position.x + 48, position.y + 48}}
    for _, force in pairs(forces.players()) do force.chart(surface, area) end
  end
  c.tag_tries = c.tag_tries + 1
  c.tagged = c.tagged or {}
  local missing = false
  for _, force in pairs(forces.players()) do
    if not c.tagged[force.index] then
      local tag = force.add_chart_tag(surface, {position = position, icon = {type = "virtual", name = "signal-skull"}})
      if tag then
        c.tagged[force.index] = tag
      else
        missing = true
      end
    end
  end
  c.tag_pending = missing and c.tag_tries < TAG_TRIES or nil
end

local function remove_tags(c)
  for _, tag in pairs(c.tagged or {}) do
    -- Old saves kept only true. A nearby skull is not proof of ownership.
    if tag ~= true and tag.valid then tag.destroy() end
  end
  c.tagged, c.tag_pending = nil, nil
end

--- The decryption of replicator cores, for every player force once the citadel has appeared.
function C.unlock_recipes(c)
  if not c or c.surface_retired or not (c.phase == "active" or c.phase == "destroyed") then return end
  for _, force in pairs(forces.players()) do
    local r = force.recipes[S.decrypt_recipe]
    if r and not r.enabled then r.enabled = true end
  end
end

local function wire_hub(c, m)
  local hub = m.hub
  m.wire_retry = nil
  if not forces.in_module(c, m, hub, E.pylon) then return end
  local copper, origin = defines.wire_connector_id.pole_copper, defines.wire_origin.script
  local own = hub.get_wire_connector(copper, true)
  if not own then m.wire_retry = game.tick + 600; return end
  for _, d in ipairs(U.NEIGHBOURS4) do
    local o = c.modules[U.key(m.x + d[1], m.y + d[2])]
    if o and forces.in_module(c, o, o.hub, E.pylon) then
      local target = o.hub.get_wire_connector(copper, true)
      if not target or not (own.is_connected_to(target, origin) or own.connect_to(target, false, origin)) then
        -- Do not rebuild an intact module to retry a missing wire.
        m.wire_retry = game.tick + 600
      end
    end
  end
end

local FOUNDRY_OF = {[E.core] = "core"}
for _, f in pairs(S.foundries) do FOUNDRY_OF[E["foundry_" .. f]] = f end

local function live_foundry(c, m)
  for _, e in pairs(m.keys) do
    if forces.key(c, m, e) and FOUNDRY_OF[e.name] and e.name ~= E.core then return true end
  end
  return false
end

local function register_foundries(c, m)
  for _, e in pairs(m.keys) do
    local f = forces.key(c, m, e) and FOUNDRY_OF[e.name]
    if f then P.add_foundry(c, e, m.key, f) end
  end
end

--- The hive is down: no growth for the pause (script/citadel.lua end_stun picks the new hive).
local function core_lost(c, cfg)
  c.stunned_until = game.tick + cfg.stun_ticks
  forces.print(cfg, {"replicator-message.core-destroyed", math.ceil(cfg.stun_ticks / 3600)})
end

local check_defeat -- defined after the defeat transition

local function repair_due(fails)
  return game.tick + state.cfg.growth_ticks * 2 ^ math.min(3, fails - 1)
end

local function on_module_built(c, k)
  if c.phase ~= "active" then return end
  local m = c.modules[k]
  local cfg = state.cfg
  local surface = state.surface(c)
  local is_core = k == c.core_key
  local relocated = is_core and c.relocating == k
  -- A script can move, remove or capture a key between placement and finish.
  for un, e in pairs(m.keys) do
    if not forces.key(c, m, e) then
      m.keys[un], c.key_of[un] = nil, nil
      P.remove_foundry(c, un)
      m.nkeys = math.max(0, m.nkeys - 1)
    end
  end
  m.built = true
  if is_core then c.relocating = nil end
  if m.nkeys <= 0 then
    -- nothing of its plan stands there (could not be placed, or destroyed while being built)
    m.ruined = true
    m.failed = (m.failed or 0) + 1
    if not is_core then m.rebuild_at = repair_due(m.failed) end
    if is_core then
      if not c.core_ever and m.failed < MAX_BUILD_FAILS then
        B.build_module(c, k, true) -- the first hive: clear the place again and retry
      else
        core_lost(c, cfg)
      end
    end
    check_defeat(c, cfg, k)
    return
  end
  if is_core then c.core_ever = true end
  m.ruined = false
  m.failed, m.rebuild_at = nil, nil
  if forces.in_module(c, m, m.hub, E.pylon) then m.restore_fails, m.restore_at = nil, nil end
  c.alive[m.type] = (c.alive[m.type] or 0) + 1
  register_foundries(c, m)
  wire_hub(c, m)
  UP.apply(c)
  local center = U.center(m.x, m.y)
  surface.request_to_generate_chunks(center, 2)
  if relocated then
    remove_tags(c)
    c.tag_position, c.tag_tries = center, 0
    chart_tags(c, surface, center)
    forces.print(cfg, {"replicator-message.new-core", U.gps(center, surface)})
  end
  if not c.shields and c.count >= cfg.shield_modules and UP.shields_available() then
    c.shields = true
    forces.print(cfg, {"replicator-message.shields"})
    UP.apply(c)
    local keys = {}
    for i, key in ipairs(c.order) do keys[i] = key end
    B.queue(c, {t = "towers", keys = keys})
  end
  if not c.accel_since and c.count >= cfg.accel_modules then
    c.accel_since = game.tick
    forces.print(cfg, {"replicator-message.acceleration", math.floor(cfg.accel_per_hour * 100 + 0.5)})
  end
end
bus.on("module_built", on_module_built)
bus.on("module_restored", function(c, k)
  if c.phase ~= "active" then return end
  local m = c.modules[k]
  check_defeat(c, state.cfg, k)
  if c.phase ~= "active" or m.ruined then return end
  register_foundries(c, m)
  wire_hub(c, m)
  if forces.in_module(c, m, m.hub, E.pylon) then
    m.restore_fails, m.restore_at = nil, nil
  else
    m.restore_fails = (m.restore_fails or 0) + 1
    m.restore_at = repair_due(m.restore_fails)
  end
end)
bus.on("droid_made", function(c, e) Q.assign(c, e) end)

---------------------------------------------------------------------------------------------------
-- Place of the citadel.
---------------------------------------------------------------------------------------------------
local function site_ok(surface, cx, cy)
  local area = U.area(cx, cy)
  if surface.count_tiles_filtered({area = area, collision_mask = "water_tile", limit = WATER_MAX + 1}) > WATER_MAX then
    return false
  end
  local around = {{cx * 32 - 32, cy * 32 - 32}, {cx * 32 + 64, cy * 32 + 64}}
  return surface.count_entities_filtered({area = around, force = forces.player_names(), limit = 1}) == 0
end

local function spawn(c, cfg, surface, cx, cy)
  c.phase = "active"
  c.site = nil
  local m = add_module(c, cx, cy, "core")
  c.core_key = m.key
  B.build_module(c, m.key, true)
  c.next_growth = game.tick + cfg.growth_ticks
  c.cull_next = game.tick + math.floor(cfg.cull_min / 2)
  local center = U.center(cx, cy)
  surface.request_to_generate_chunks(center, 6)
  -- the corridor to the player base: the squads cannot find paths through chunks never generated
  if c.base then
    local dx, dy = c.base.x - center.x, c.base.y - center.y
    local steps = math.ceil(math.sqrt(dx * dx + dy * dy) / 64)
    for i = 1, steps do
      surface.request_to_generate_chunks({center.x + dx * i / steps, center.y + dy * i / steps}, 1)
    end
  end
  c.tag_position = center
  chart_tags(c, surface, center)
  forces.print(cfg, {"replicator-message.appeared", U.gps(center, surface)})
  C.unlock_recipes(c)
end

local function site_step(c, cfg, surface)
  local s = c.site
  if not s.cx then
    local force = game.forces.player or forces.players()[1]
    local base = force.get_spawn_position(surface)
    c.base = {x = base.x, y = base.y}
    local angle = U.random(c) * 2 * math.pi
    local chunks = cfg.base_radius + cfg.distance + 5 * math.floor(s.attempt / 8)
    local x, y = base.x + math.cos(angle) * chunks * 32, base.y + math.sin(angle) * chunks * 32
    s.cx, s.cy = U.chunk_of({x, y})
    s.wait = 0
    surface.request_to_generate_chunks({x, y}, 2)
    return
  end
  if not surface.is_chunk_generated({s.cx, s.cy}) then
    s.wait = s.wait + 1
    if s.wait > SITE_WAIT then
      s.attempt, s.cx = s.attempt + 1, nil
    end
    return
  end
  if site_ok(surface, s.cx, s.cy) then
    spawn(c, cfg, surface, s.cx, s.cy)
  else
    s.attempt, s.cx = s.attempt + 1, nil
  end
end

---------------------------------------------------------------------------------------------------
-- Growth.
---------------------------------------------------------------------------------------------------
--- "ok", "wait" (being generated) or false.
local function chunk_ok(surface, x, y)
  if not surface.is_chunk_generated({x, y}) then
    surface.request_to_generate_chunks(U.center(x, y), 1)
    return "wait"
  end
  local area = U.area(x, y)
  if surface.count_tiles_filtered({area = area, collision_mask = "water_tile", limit = WATER_MAX + 1}) > WATER_MAX then
    return false
  end
  if surface.count_entities_filtered({area = area, force = forces.player_names(), limit = 1}) > 0 then return false end
  return "ok"
end

local function pick_chunk(c, surface, synchronous)
  local now = game.tick
  for _, candidate in ipairs(frontier.candidates(c, now)) do
    local ok = chunk_ok(surface, candidate.x, candidate.y)
    if ok == "ok" then return candidate.x, candidate.y end
    -- Admin growth explicitly waits for requested chunks; ordinary growth
    -- defers ungenerated sites just like water or player-occupied sites.
    if ok == false or not synchronous then c.blocked[candidate.key] = now + BLOCK_TICKS end
  end
end

local function ready_to_repair(m, field, fails)
  -- Old saves that had stopped retrying resume after a cooldown, not all at once.
  if not m[field] and (fails or 0) >= MAX_BUILD_FAILS then m[field] = repair_due(fails) end
  return (m[field] or 0) <= game.tick
end

local function grow(c, cfg, surface)
  c.next_growth = game.tick + cfg.growth_ticks
  UP.adapt(c)
  I.prune(c)
  -- Rotate repairs so an earlier blocked module cannot starve later ones. When nothing is
  -- due (including during a failed repair's cooldown), growth can build normally.
  local n = #c.order
  for j = 1, n do
    local i = ((c.repair_cursor or 0) + j - 1) % n + 1
    local m = c.modules[c.order[i]]
    if m.ruined and m.type ~= "core" and ready_to_repair(m, "rebuild_at", m.failed) then
      c.repair_cursor = i
      B.build_module(c, m.key, false)
      return
    elseif m.built and not m.ruined and not forces.in_module(c, m, m.hub, E.pylon)
      and ready_to_repair(m, "restore_at", m.restore_fails) then
      c.repair_cursor = i
      B.restore_module(c, m.key)
      return
    end
  end
  local x, y = pick_chunk(c, surface)
  if not x then
    c.next_growth = game.tick + GROWTH_RETRY
    return
  end
  local m = add_module(c, x, y, M.choose(c, UP.shields_available()))
  B.build_module(c, m.key, true)
end

---------------------------------------------------------------------------------------------------
-- Losses.
---------------------------------------------------------------------------------------------------
local function defeat(c, cfg)
  if c.phase ~= "active" then return end
  c.phase = "destroyed"
  c.stunned_until, c.relocating = nil, nil
  forces.print(cfg, {"replicator-message.destroyed"}, {r = 0.4, g = 1, b = 0.4})
  Q.disband_all(c)
  B.collapse(c)
  for _, r in pairs(c.units.list) do
    if forces.owns(c, r.e) then r.e.destroy() end
  end
  c.units = {list = {}, index = {}}
  c.foundries, c.foundry_index = {}, {}
  remove_tags(c)
end
C.defeat = defeat

check_defeat = function(c, cfg, finishing)
  if c.phase ~= "active" or not c.core_ever or c.relocating or not core_down(c) then return end
  if P.foundry_count(c) > 0 or B.foundry_pending(c, finishing) then return end
  -- A placed foundry counts even before it is registered for production.
  for _, k in ipairs(c.order) do
    local m = c.modules[k]
    if M.types[m.type].cat == "production" and live_foundry(c, m) then return end
  end
  defeat(c, cfg)
end

--- Peaceful map: the citadel leaves without a word. Its squads, droids, buildings and map tag go (destroyed, not
--- killed: no loot, no explosions); the floor tiles stay. The state starts over, so if the peace ends the citadel
--- comes again by the evolution.
local function withdraw(c, surface)
  B.pause()
  Q.disband_all(c)
  remove_tags(c)
  for _, e in pairs(surface.find_entities_filtered({force = S.force})) do
    if forces.owns(c, e) then e.destroy({raise_destroy = true}) end
    if c.phase ~= "active" or not surface.valid then return end
  end
  local overrides = c.overrides
  state.new().overrides = overrides
end

local function key_lost(c, m, unit_number)
  local cfg = state.cfg
  m.keys[unit_number] = nil
  c.key_of[unit_number] = nil
  P.remove_foundry(c, unit_number)
  m.nkeys = math.max(0, m.nkeys - 1)
  if m.built and m.nkeys == 0 and not m.ruined then
    m.ruined = true
    c.alive[m.type] = math.max(0, (c.alive[m.type] or 1) - 1)
    c.stats.modules_lost = c.stats.modules_lost + 1
    UP.apply(c)
    if m.key == c.core_key then core_lost(c, cfg) end
  end
  check_defeat(c, cfg)
end

--- After the pause: the farthest foundry module from the base becomes the new core.
local function end_stun(c, cfg)
  c.stunned_until = nil
  if not core_down(c) then return end -- legacy stun caused by a duplicate admin-built hive
  local best, best_d
  for _, k in ipairs(c.order) do
    local m = c.modules[k]
    if usable(m) and M.types[m.type].cat == "production" and live_foundry(c, m) then
      local d = c.base and U.dist2(U.center(m.x, m.y), c.base) or 0
      if not best_d or d > best_d then best, best_d = m, d end
    end
  end
  if not best then
    defeat(c, cfg)
    return
  end
  local old = c.core_key and c.modules[c.core_key]
  if old and old ~= best then
    old.type = "foundry-light" -- the old core is rebuilt later as a foundry
    old.failed, old.rebuild_at = nil, nil
  end
  for un in pairs(best.keys) do
    P.remove_foundry(c, un)
    c.key_of[un] = nil
  end
  c.alive[best.type] = math.max(0, (c.alive[best.type] or 1) - 1)
  best.type = "core"
  best.built = false
  best.ruined = false
  c.relocating = best.key
  B.queue(c, {t = "demolish", k = best.key})
  B.build_module(c, best.key, false)
  c.core_key = best.key
  c.next_growth = game.tick + cfg.growth_ticks
  UP.apply(c)
end

--- A key building whose entity is gone without a death event (another script): a few modules per look.
local function validate_keys(c)
  local n = #c.order
  if n == 0 then return end
  for _ = 1, math.min(n, 4) do
    local i = (c.validate_cursor or 0) % n + 1
    c.validate_cursor = i
    local m = c.modules[c.order[i]]
    if m and m.built then
      if m.hub and not forces.in_module(c, m, m.hub, E.pylon) then m.hub, m.wire_retry = nil, nil end
      if m.tower and not forces.in_module(c, m, m.tower, E.shield_tower) then m.tower = nil end
      if m.wire_retry and m.wire_retry <= game.tick then wire_hub(c, m) end
      for un, e in pairs(m.keys) do
        if not forces.key(c, m, e) then
          key_lost(c, m, un)
          if c.phase ~= "active" then return end
        end
      end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Events.
---------------------------------------------------------------------------------------------------
local credit -- robotarmy-reforged kill credit available (looked up once)

local function in_city(c, position)
  local b = c.bbox
  if not b then return false end
  local x, y = U.chunk_of(position)
  return x >= b[1] - 1 and x <= b[3] + 1 and y >= b[2] - 1 and y <= b[4] + 1
end

function C.on_entity_died(event)
  local c = state.get()
  if not c or c.phase ~= "active" then return end
  local e = event.entity
  if not e or not forces.owns(c, e) then return end
  local killer = event.force
  local by_player = killer and forces.is_player(killer)
  local position = by_player and e.position
  if e.type == "unit" then
    if P.remove_unit(c, e.unit_number) then
      P.on_lost(c)
      c.stats.lost = c.stats.lost + 1
      UP.on_death(c, event.damage_type and event.damage_type.name)
    end
    if by_player then I.add_danger(c, e.position, 1) end
    local cause = event.cause
    if cause and cause.valid and cause.type == "unit" and cause.force ~= e.force then
      if credit == nil then
        credit = remote.interfaces["robotarmy-reforged"] ~= nil and remote.interfaces["robotarmy-reforged"].credit_kill ~= nil
      end
      if credit then remote.call("robotarmy-reforged", "credit_kill", cause) end
    end
  else
    local k = c.key_of[e.unit_number]
    if k and c.modules[k] then key_lost(c, c.modules[k], e.unit_number) end
  end
  if by_player and c.phase == "active" and in_city(c, position) then
    c.alarm = {position = position, tick = game.tick}
  end
end

--- Heartbeat, every 60 ticks.
function C.heartbeat()
  local c = state.get()
  if not c or c.phase == "suspended_merge" or c.surface_retired then return end
  if not c.surface_ref and not state.pin(c) then B.pause(); return end
  local cfg = state.cfg
  c.beat = c.beat + 1
  local phase = c.phase
  if phase == "destroyed" or not cfg.enabled then return end
  -- once a minute: forces made by other mods may have become AI controlled after their creation
  if c.beat % 60 == 30 then forces.ensure(); B.sync(c) end
  if phase == "dormant" or phase == "warned" then
    if c.beat % 60 == 0 or (c.spawn_tick and game.tick >= c.spawn_tick) or c.late_message then
      check_evolution(c, cfg)
    end
    return
  end
  local surface = state.surface(c)
  if not surface then return end
  -- a peaceful map (also peaceful mode switched on later); a citadel placed through the remote interface stays
  if not c.forced and C.peaceful(c) then
    if phase == "active" then withdraw(c, surface) else c.phase, c.site = "warned", nil end
    return
  end
  if phase == "siting" then
    -- Stop automatic placement without withdrawing an already built city or changing manual spawns.
    if surface.no_enemies_mode and not c.forced then return end
    site_step(c, cfg, surface)
    return
  end

  P.step(c, cfg, surface)
  if c.phase ~= "active" then return end
  Q.step(c, cfg, surface)
  local radars = M.powered_radars(c, surface)
  for _ = 1, radars do I.scan(c, surface, cfg.base_radius) end
  I.maintain(c, surface, radars > 0)
  if c.beat % 5 == 0 then
    Q.recruit(c, cfg)
    SUP.repair(c, surface)
    validate_keys(c)
    if c.phase ~= "active" then return end
  end
  if c.beat % 60 == 0 then SUP.jam(c, surface) end
  if c.tag_pending and c.beat % 5 == 0 then chart_tags(c, surface, c.tag_position) end
  if game.tick >= (c.cull_next or 0) then
    SUP.cull(c, cfg, surface)
    if c.phase ~= "active" or not surface.valid then return end
    c.cull_next = game.tick + cfg.cull_min + U.random_int(c, math.max(1, cfg.cull_jitter))
  end
  if c.stunned_until then
    -- Do not convert a module while its queued construction or restoration can still write to it.
    if game.tick >= c.stunned_until and not B.busy(c) then end_stun(c, cfg) end
  elseif game.tick >= (c.next_growth or 0) and not B.busy(c) then
    grow(c, cfg, surface)
  end
end

---------------------------------------------------------------------------------------------------
-- Commands for tests and admins (remote interface).
---------------------------------------------------------------------------------------------------
--- Places the citadel now (at the given chunk, or by the normal search).
function C.force_spawn(x, y)
  local c = state.get()
  local cfg = state.cfg
  if not c or c.phase == "active" or c.phase == "destroyed" or c.phase == "suspended_merge" then return false end
  if x ~= nil or y ~= nil then
    if type(x) ~= "number" or type(y) ~= "number" or not (math.abs(x) < 1000000 and math.abs(y) < 1000000) then return false end
  end
  local surface = state.pin(c)
  if not surface then return false end
  if x and y then
    local force = game.forces.player or forces.players()[1]
    local base = force.get_spawn_position(surface)
    c.base = {x = base.x, y = base.y}
    local cx, cy = U.chunk_of({x, y})
    surface.request_to_generate_chunks({x, y}, 2)
    surface.force_generate_chunk_requests()
    if not surface.valid or not surface.is_chunk_generated({cx, cy}) or c.phase == "suspended_merge" then return false end
    c.forced = true
    spawn(c, cfg, surface, cx, cy)
  else
    c.forced = true
    c.phase = "siting"
    c.site = {attempt = 0}
  end
  return true
end

--- Grows the citadel by n modules now (optionally of one type).
function C.force_grow(n, module_type)
  local c = state.get()
  if not c or c.phase ~= "active" or module_type == "core" then return 0 end
  if n ~= nil and (type(n) ~= "number" or n < 1 or n % 1 ~= 0) then return 0 end
  if module_type ~= nil and not M.types[module_type] then return 0 end
  if M.types[module_type] and M.types[module_type].shields and UP.shield_limit(module_type) == 0 then return 0 end
  local surface = state.pin(c)
  if not surface then return 0 end
  surface.force_generate_chunk_requests()
  local done = 0
  for _ = 1, n or 1 do
    if not surface.valid or c.phase ~= "active" then break end
    local x, y = pick_chunk(c, surface, true)
    if not x then
      surface.force_generate_chunk_requests()
      if not surface.valid or c.phase ~= "active" then break end
      x, y = pick_chunk(c, surface, true)
    end
    if not x then break end
    local t = (module_type and M.types[module_type]) and module_type or M.choose(c, UP.shields_available())
    local m = add_module(c, x, y, t)
    B.build_module(c, m.key, true)
    done = done + 1
  end
  return done
end

function C.status()
  local c = state.get()
  if not c then return nil end
  local types = {}
  for k, v in pairs(c.alive) do types[k] = v end
  local ruined = 0
  for _, m in pairs(c.modules) do if m.ruined then ruined = ruined + 1 end end
  return {
    phase = c.phase, modules = c.count, ruined = ruined, alive = types, core = c.core_key and not core_down(c),
    stunned_until = c.stunned_until, next_growth = c.next_growth, shields = c.shields or false,
    accelerating = c.accel_since ~= nil, upgrades = c.upgrades, focus = c.focus, droids = P.unit_count(c),
    foundries = P.foundry_count(c), squads = #c.waves, forming = c.forming and c.forming.count or 0,
    known_chunks = I.count(c), building = B.busy(c), queued_jobs = B.size(c), surface_missing = not state.surface(c),
    stats = c.stats, last_jam = c.last_jam,
    bbox = c.bbox, base = c.base, center = c.tag_position,
    core_position = c.core_key and (function() local x, y = U.unkey(c.core_key) return U.center(x, y) end)(),
  }
end

--- Every module: position, type, state, key buildings and the last placement (inspection).
function C.modules()
  local c = state.get()
  local out = {}
  if not c then return out end
  for i, k in ipairs(c.order) do
    local m = c.modules[k]
    out[i] = {x = m.x, y = m.y, type = m.type, built = m.built, ruined = m.ruined, keys = m.nkeys,
      hub = forces.in_module(c, m, m.hub, E.pylon), tower = forces.in_module(c, m, m.tower, E.shield_tower),
      wire_retry = m.wire_retry,
      planned = m.planned, placed = m.placed, missed = m.missed, core = k == c.core_key}
  end
  return out
end

--- Attacking squads and the gathering one (inspection).
function C.squads()
  local c = state.get()
  local out = {}
  if not c then return out end
  for i, w in ipairs(c.waves) do
    local g = forces.owns(c, w.group) and w.group or nil
    local detached = 0
    for _, e in ipairs(w.launch_members or w.return_members or w.raid_members or {}) do
      if forces.owns(c, e) and e.commandable and not e.commandable.parent_group then detached = detached + 1 end
    end
    out[i] = {id = w.id, phase = w.phase, size0 = w.size0, steps = w.steps, target = w.target,
      size = g and g.valid and #g.members or 0, position = g and g.valid and g.position or nil,
      order_reason = w.order_reason, progress_tick = w.progress_tick, detached = detached,
      roster_complete = w.launch_members ~= nil, group_state = g and g.valid and g.state or nil}
  end
  local f = c.forming
  out.forming = f and forces.owns(c, f.group) and {count = #f.group.members, target = f.target,
    defending = f.defending ~= nil, position = f.group.position} or nil
  return out
end

--- Overrides of the map settings (tests, admins): keys of state.cfg, e.g. growth_ticks, stun_ticks,
--- base_radius, distance, squad_base, cull_min. nil clears them. Kept in the save.
function C.configure(overrides)
  local c = state.get()
  if not c then return false end
  local next_overrides
  if overrides ~= nil then
    if type(overrides) ~= "table" then error("Ожидается таблица настроек или nil") end
    next_overrides = {}
    for k, v in pairs(c.overrides or {}) do next_overrides[k] = v end
    for k, v in pairs(overrides) do
      if not state.valid_override(k, v) then error("Неизвестная или некорректная настройка " .. tostring(k)) end
      next_overrides[k] = v
    end
  end
  c.overrides = next_overrides
  state.read_settings()
  B.sync(c)
  return true
end

C.add_module = add_module

return C
