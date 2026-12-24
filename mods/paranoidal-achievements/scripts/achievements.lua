-- Scripted achievements (prototypes/scripted.lua, trackers in scripts/trackers.lua). A module of
-- control.lua: its handlers go through scripts/events.lua, its polls run from the on_tick handler of
-- control.lua, the production statistics come from the milestones cycle (milestones/tracker.lua).
-- Achievements are an addition to the game, so this script must never disturb it:
--   * every tracker runs inside pcall; a failing tracker is switched off with a log line until the
--     next configuration change, the others keep working;
--   * a tracker is active only when its achievement prototypes exist (the data stage skips them when
--     a mod, an entity or an item is missing) and a remote interface is called only when it exists;
--   * the map setting pauses achievement progress; death safety facts remain observable;
--   * a setup failure leaves tracking inert instead of stopping the load; status explains the failure.
-- Unlocks: player progress unlocks for that player, force progress for all players of the force,
-- world progress for everyone. Force and world unlocks are repeated for players who join later.

local LOG = "paranoidal-achievements: "
local SETTING = "mxlr-scripted-achievements"

local naming = require("prototypes.naming")
local trackers = require("scripts.trackers")
local events = require("scripts.events")
local sandbox = require("scripts.sandbox")
local force_progress = require("scripts.force_progress")
local rockets = require("scripts.rocket_history")
local selection = require("prototypes.entity-selection")

local M = {}
local core = {}
local active = {}   -- tracker name -> runtime entries {id, params, amounts, names[tier]}
local enabled = true
local registration_ok = false
local setup_error
local static_failures = {}

local function read_setting()
  local setting = settings.global[SETTING]
  enabled = setting == nil or setting.value ~= false
end

local function ensure_storage()
  storage.mxlr = storage.mxlr or {}
  local s = storage.mxlr
  s.broken = s.broken or {}
  s.players = s.players or {}
  s.forces = s.forces or {}
  s.world = s.world or {}
  s.unlocked = s.unlocked or {}
  s.unlocked.players = s.unlocked.players or {}
  s.unlocked.forces = s.unlocked.forces or {}
  s.unlocked.world = s.unlocked.world or {}
end

-- Runs a tracker function; an error switches the tracker off instead of stopping the game.
-- Returns the first result of fn (nil when the tracker is off or failed).
local function run(tracker_name, fn, ...)
  local s = storage.mxlr
  if not (registration_ok and (enabled or tracker_name == "core") and s) or s.broken[tracker_name] then return end
  local ok, result = pcall(fn, ...)
  if not ok then
    s.broken[tracker_name] = tostring(result)
    if tracker_name == "core" then
      for _, data in pairs(s.players) do data.deaths_known = false end
    end
    log(LOG .. "tracker " .. tracker_name .. " stopped until the next configuration change: " .. tostring(result))
    return
  end
  return result
end

---------------------------------------------------------------------------------------------------
-- Core API for trackers

function core.player_data(player_index)
  local players = storage.mxlr.players
  local data = players[player_index]
  if not data then
    data = {}
    players[player_index] = data
  end
  -- Legacy tracking could miss deaths while disabled: do not invent a verified zero.
  if data.death_tracking_version ~= 1 then
    data.deaths_known = false
    data.death_tracking_version = 1
  end
  if data.tracked_deaths == nil then data.tracked_deaths = data.deaths or 0 end
  return data
end

function core.force_data(force_index)
  local forces = storage.mxlr.forces
  local data = forces[force_index]
  if not data then
    data = {}
    forces[force_index] = data
  end
  return data
end

function core.world()
  return storage.mxlr.world
end

---------------------------------------------------------------------------------------------------
-- Blueprint Sandboxes: nothing done in a lab counts. Its forces ("bpsb-sb-...") get no progress or
-- unlocks, and tracker events of a player, entity, train, research or surface in a lab are ignored.

local sandboxes = sandbox.active

core.is_sandbox_force = sandbox.is_force
core.is_sandbox_surface = sandbox.is_surface

function core.player_in_sandbox(player)
  return sandboxes and player ~= nil and player.valid
    and (core.is_sandbox_force(player.force) or core.is_sandbox_surface(player.surface)
      or core.is_sandbox_surface(player.physical_surface))
end

local function entity_in_sandbox(entity)
  return entity ~= nil and entity.valid
    and (core.is_sandbox_surface(entity.surface) or core.is_sandbox_force(entity.force))
end

local EVENT_ENTITIES = {"entity", "rocket_silo", "rocket", "cargo_pod", "cause", "robot"}

local function event_in_sandbox(event)
  if not (sandboxes and type(event) == "table") then return false end
  if event.player_index and core.player_in_sandbox(game.get_player(event.player_index)) then return true end
  for _, key in ipairs(EVENT_ENTITIES) do
    local entity = event[key]
    if entity and entity.object_name == "LuaEntity" and entity_in_sandbox(entity) then return true end
  end
  local train = event.train
  if train and train.valid then
    local carriage = train.front_stock
    if carriage and entity_in_sandbox(carriage) then return true end
  end
  local research = event.research
  if research and research.valid and core.is_sandbox_force(research.force) then return true end
  local force = event.force or event.force_index and game.forces[event.force_index]
  if force and force.object_name == "LuaForce" and core.is_sandbox_force(force) then return true end
  if event.surface_index and core.is_sandbox_surface(game.get_surface(event.surface_index)) then return true end
  return false
end

-- A dispatch shares one event table. The trackers only read the event and game;
-- nested dispatches replace the cache, forcing a fresh lookup on return.
local last_event, last_ignored
local function outside_sandbox(fn)
  if not sandboxes then return fn end
  return function(event, ...)
    if event ~= last_event then
      last_ignored = event_in_sandbox(event)
      last_event = event
    end
    if not last_ignored then return fn(event, ...) end
  end
end

-- Forces that have players, in index order (Blueprint Sandboxes forces excluded).
function core.player_forces()
  local list = {}
  for _, force in pairs(game.forces) do
    if #force.players > 0 and not core.is_sandbox_force(force) then table.insert(list, force) end
  end
  table.sort(list, function(a, b) return a.index < b.index end)
  return list
end

-- Aggregate counts must exclude lab surfaces even when sandbox isolation is "none".
-- A snapshot is optional and belongs to one force in the count poll, up to the next possible unlock.
function core.count_entities(force, names, sample)
  if #names == 0 then return 0 end
  local total = 0
  if sample then
    local counts = sample.counts
    for _, name in ipairs(names) do
      local count = counts[name]
      if count == nil then
        count = force.get_entity_count(name)
        counts[name] = count
      end
      total = total + count
    end
  else
    for _, name in ipairs(names) do total = total + force.get_entity_count(name) end
  end
  if total > 0 and sandboxes then
    if sample then
      local labs = sample.labs
      if not labs then
        labs = {}
        for _, surface in pairs(game.surfaces) do
          if core.is_sandbox_surface(surface) then labs[#labs + 1] = surface end
        end
        sample.labs = labs
      end
      for _, surface in ipairs(labs) do
        total = total - surface.count_entities_filtered{force=force, name=names}
      end
    else
      for _, surface in pairs(game.surfaces) do
        if core.is_sandbox_surface(surface) then
          total = total - surface.count_entities_filtered{force=force, name=names}
        end
      end
    end
  end
  return math.max(0, total)
end

local function unlock_player(player, name)
  if not (player and player.valid and player.connected and prototypes.achievement[name]) then return end
  local unlocked = storage.mxlr.unlocked.players
  local done = unlocked[player.index]
  if not done then
    done = {}
    unlocked[player.index] = done
  end
  if done[name] then return end
  player.unlock_achievement(name)
  done[name] = true
end

local function is_force(scope)
  return type(scope) ~= "string" and scope.object_name == "LuaForce"
end

function core.is_done(scope, runtime, tier)
  local name = runtime.names[tier or 1]
  if not name then return true end
  local unlocked = storage.mxlr.unlocked
  if scope == "world" then return unlocked.world[name] == true end
  if is_force(scope) then
    local list = unlocked.forces[scope.index]
    return list ~= nil and list[name] == true
  end
  local list = unlocked.players[scope.index]
  local pending = core.player_data(scope.index).pending_unlocks
  return (list and list[name] == true) or (pending and pending[name] == true) or false
end

-- scope: a LuaPlayer, a LuaForce or "world".
function core.unlock(scope, runtime, tier)
  local name = runtime.names[tier or 1]
  if not name or scope == nil then return end
  local unlocked = storage.mxlr.unlocked
  if scope == "world" then
    if unlocked.world[name] then return end
    unlocked.world[name] = true
    for _, player in pairs(game.connected_players) do unlock_player(player, name) end
  elseif is_force(scope) then
    if core.is_sandbox_force(scope) then return end
    local list = unlocked.forces[scope.index]
    if not list then
      list = {}
      unlocked.forces[scope.index] = list
    end
    if list[name] then return end
    list[name] = true
    for _, player in pairs(scope.connected_players) do unlock_player(player, name) end
  else
    if core.player_in_sandbox(scope) then return end
    if scope.connected then
      unlock_player(scope, name)
    elseif not core.is_done(scope, runtime, tier) then
      local data = core.player_data(scope.index)
      data.pending_unlocks = data.pending_unlocks or {}
      data.pending_unlocks[name] = true
    end
  end
end

-- Unlocks every tier whose amount is reached by value.
function core.progress(scope, runtime, value)
  if type(value) ~= "number" then return end
  for tier, amount in ipairs(runtime.amounts) do
    if value >= amount then core.unlock(scope, runtime, tier) end
  end
end

local function replay(player)
  if not enabled or not (player and player.valid) then return end
  local unlocked = storage.mxlr.unlocked
  local data = core.player_data(player.index)
  if player.connected and data.pending_unlocks and not core.player_in_sandbox(player) then
    for name in pairs(data.pending_unlocks) do
      if prototypes.achievement[name] then unlock_player(player, name); data.pending_unlocks[name] = nil end
    end
    if not next(data.pending_unlocks) then data.pending_unlocks = nil end
  end
  for name in pairs(unlocked.world) do unlock_player(player, name) end
  local list = unlocked.forces[player.force.index]
  if list then
    for name in pairs(list) do unlock_player(player, name) end
  end
end

---------------------------------------------------------------------------------------------------
-- Core events: unlock replays and the death counter used by several trackers.

local core_events = {
  on_player_created = function(event)
    local data = core.player_data(event.player_index)
    data.deaths, data.deaths_known, data.tracked_deaths = 0, true, 0
    replay(game.get_player(event.player_index))
  end,
  on_player_joined_game = function(event)
    core.player_data(event.player_index).last_position = nil
    replay(game.get_player(event.player_index))
  end,
  on_player_changed_surface = function(event)
    local data = storage.mxlr.players[event.player_index]
    if not data then return end
    if data.last_position and data.last_position.surface ~= game.get_player(event.player_index).physical_surface_index then
      data.last_position = nil
    end
    if data.pending_unlocks then replay(game.get_player(event.player_index)) end
  end,
  on_player_driving_changed_state = function(event)
    core.player_data(event.player_index).last_position = nil
  end,
  on_player_changed_force = function(event)
    core.player_data(event.player_index).last_position = nil
    replay(game.get_player(event.player_index))
  end,
  on_player_removed = function(event)
    storage.mxlr.players[event.player_index] = nil
    storage.mxlr.unlocked.players[event.player_index] = nil
  end,
  on_pre_player_died = function(event)
    if core.player_in_sandbox(game.get_player(event.player_index)) then return end
    local data = core.player_data(event.player_index)
    data.last_position = nil
    data.deaths = (data.deaths or 0) + 1
  end,
}

---------------------------------------------------------------------------------------------------
-- Registration

local handlers, filters, polls, inputs, consumers = {}, {}, {}, {}, {}

local function add_handler(event_name, tracker_name, fn, filter)
  handlers[event_name] = handlers[event_name] or {}
  table.insert(handlers[event_name], {tracker_name, fn})
  if filter == nil then
    filters[event_name] = false
  elseif filters[event_name] ~= false then
    filters[event_name] = filters[event_name] or {}
    for _, item in ipairs(filter) do table.insert(filters[event_name], item) end
  end
end

local function static_failure(name, reason)
  static_failures[name] = tostring(reason)
  active[name] = nil
  log(LOG .. "tracker " .. name .. " not registered: " .. tostring(reason))
end

local function prepare_entries()
  for _, entry in ipairs(require("prototypes.scripted")) do
    local tracker = trackers[entry.tracker]
    if tracker and not static_failures[entry.tracker] then
      local ok, runtime = pcall(function()
        local amounts = naming.amounts(entry)
        local names, any = {}, false
        for tier = 1, #amounts do
          local name = naming.name(entry, tier)
          if prototypes.achievement[name] then names[tier], any = name, true end
        end
        local candidate = {id = entry.id, params = entry.params or {}, needs = entry.needs, amounts = amounts, names = names}
        if any and (not tracker.prepare or tracker.prepare(candidate) ~= false) then return candidate end
      end)
      if not ok then
        static_failure(entry.tracker, runtime)
      elseif runtime then
        active[entry.tracker] = active[entry.tracker] or {}
        table.insert(active[entry.tracker], runtime)
      end
    end
  end
end

-- Evaluate every user callback and validate the registration shape before committing any of it.
local function plan_tracker(tracker, entries)
  local planned_filters = {}
  for event_name, fn in pairs(tracker.events or {}) do
    assert(type(event_name) == "string" and type(fn) == "function", "invalid event handler")
    local filter = tracker.filters and tracker.filters[event_name] and tracker.filters[event_name](entries)
    if filter ~= nil then
      assert(type(filter) == "table", "invalid event filter list")
      for index, value in pairs(filter) do
        assert(type(index) == "number" and index >= 1 and index <= #filter and index == math.floor(index)
          and type(value) == "table" and type(value.filter) == "string", "invalid event filter entry")
      end
    end
    planned_filters[event_name] = filter or false
  end
  if tracker.poll then
    local every = tracker.poll.every
    assert(type(every) == "number" and every > 0 and every < math.huge and every % 60 == 0
      and type(tracker.poll.run) == "function", "invalid poll")
  end
  if tracker.statistics then
    assert(type(tracker.statistics.needs) == "function" and type(tracker.statistics.receive) == "function",
      "invalid statistics consumer")
  end
  for name, fn in pairs(tracker.inputs or {}) do
    assert(type(name) == "string" and type(fn) == "function", "invalid custom input handler")
  end
  return planned_filters
end

local function register_static()
  for event_name, fn in pairs(core_events) do add_handler(event_name, "core", fn) end

  local names = {}
  for tracker_name in pairs(active) do table.insert(names, tracker_name) end
  table.sort(names)
  local plans = {}
  for _, tracker_name in ipairs(names) do
    local ok, plan = pcall(plan_tracker, trackers[tracker_name], active[tracker_name])
    if ok then plans[tracker_name] = plan else static_failure(tracker_name, plan) end
  end
  for _, tracker_name in ipairs(names) do
    local tracker, entries = trackers[tracker_name], active[tracker_name]
    if plans[tracker_name] then
      for event_name, fn in pairs(tracker.events or {}) do
        local filter = plans[tracker_name][event_name]
        local guarded = outside_sandbox(fn)
        add_handler(event_name, tracker_name, function(event) guarded(event, entries, core) end, filter or nil)
      end
      if tracker.poll then
        table.insert(polls, {tracker_name, tracker.poll.every, function() tracker.poll.run(entries, core) end})
      end
      if tracker.statistics then table.insert(consumers, {tracker_name, tracker.statistics, entries}) end
      for input_name, fn in pairs(tracker.inputs or {}) do
        if prototypes.custom_input[input_name] then
          local guarded = outside_sandbox(fn)
          inputs[input_name] = function(event) run(tracker_name, guarded, event, entries, core) end
        end
      end
    end
  end

  local event_names = {}
  for event_name in pairs(handlers) do table.insert(event_names, event_name) end
  table.sort(event_names)
  for _, event_name in ipairs(event_names) do
    local list = handlers[event_name]
    local id = defines.events[event_name]
    if id then
      local filter = filters[event_name]
      events.on(id, function(event)
        for _, handler in ipairs(list) do run(handler[1], handler[2], event) end
      end, filter and #filter > 0 and filter or nil)
    else
      log(LOG .. "unknown event " .. event_name)
    end
  end

  for index, poll in ipairs(polls) do poll[4] = (index * 60) % poll[2] end

  local input_names = {}
  for input_name in pairs(inputs) do table.insert(input_names, input_name) end
  table.sort(input_names)
  for _, input_name in ipairs(input_names) do events.on(input_name, inputs[input_name]) end

  -- Production statistics: read by the milestones cycle for the forces it tracks (forces with
  -- players, Blueprint Sandboxes forces excluded). statistics.needs(entries, core, force, tick) returns
  -- {[key] = {[name] = true}} or nil; statistics.receive(entries, core, force, totals) gets the totals.
  table.sort(consumers, function(a, b) return a[1] < b[1] end)
  for _, consumer in ipairs(consumers) do
    local tracker_name, statistics, entries = consumer[1], consumer[2], consumer[3]
    local function own_force(force_name)
      local force = game.forces[force_name]
      if force and force.valid and #force.players > 0 and not core.is_sandbox_force(force) then return force end
    end
    add_statistics_consumer({
      needs = function(force_name, tick)
        local force = own_force(force_name)
        if force then return run(tracker_name, statistics.needs, entries, core, force, tick) end
      end,
      receive = function(force_name, totals)
        local force = own_force(force_name)
        if force then run(tracker_name, statistics.receive, entries, core, force, totals) end
      end,
    })
  end
end

-- Polls of the trackers, called by control.lua on every tick that is a multiple of 60.
function M.poll(tick)
  -- Housekeeping also expires failed orders while awards are paused. Keep the
  -- poll slots of existing trackers stable across upgrades and old saves.
  local world = storage.mxlr and storage.mxlr.world
  if world and world.cargo_pods and tick % 3600 == 0 then rockets.prune(world, tick) end
  if not (enabled and registration_ok) then return end
  for _, poll in ipairs(polls) do
    if tick % poll[2] == poll[4] then run(poll[1], poll[3]) end
  end
end

-- Custom events of other mods: their ids come from remote interfaces, so they are registered in
-- on_init and on_load. Rebuild after configuration changes too, when all
-- providers have initialized. Never append a second copy of a live tracker.
local function register_custom()
  events.clear_dynamic()
  for tracker_name, entries in pairs(active) do
    local tracker = trackers[tracker_name]
    if tracker.custom then
      local ok, map = pcall(tracker.custom)
      if ok and type(map) == "table" then
        for id, fn in pairs(map) do
          local guarded = outside_sandbox(fn)
          local registered, err = pcall(events.dynamic, id, function(event)
            run(tracker_name, guarded, event, entries, core)
          end)
          if not registered then log(LOG .. "event of " .. tracker_name .. " not registered: " .. tostring(err)) end
        end
      elseif not ok then
        log(LOG .. "events of tracker " .. tracker_name .. " not registered: " .. tostring(map))
      end
    end
  end
end

local function setup_trackers()
  local names = {}
  for tracker_name, entries in pairs(active) do
    table.insert(names, tracker_name)
    local tracker = trackers[tracker_name]
    if tracker.setup then run(tracker_name, tracker.setup, entries, core) end
  end
  table.sort(names)
  log(LOG .. #names .. " trackers active: " .. table.concat(names, ", "))
end

local ok, err = pcall(function()
  prepare_entries()
  register_static()
end)
selection.release()
registration_ok = ok
if not ok then
  setup_error = tostring(err)
  log(LOG .. "scripted achievements disabled: " .. setup_error)
  active = {}
end

local function reconcile_force(force)
  local data = core.force_data(force.index)
  local counters = {workshop="repaired", ["electric-kills"]="electric_kills", launches="launches",
    paint="paints", ["auto-deconstruct"]="auto_deconstructed"}
  for tracker_name, field in pairs(counters) do
    for _, entry in ipairs(active[tracker_name] or {}) do
      local value = data[field]
      if tracker_name == "workshop" and entry.params.normalized then value = data.normalized_repairs end
      core.progress(force, entry, value or 0)
    end
  end
  for _, entry in ipairs(active["owner-facts"] or {}) do
    if data.owner_facts and data.owner_facts[entry.params.source] then core.progress(force, entry, 1) end
  end
  if data.launch_ticks and active["launch-rate"] then
    local recent = rockets.count(data, game.tick)
    for _, entry in ipairs(active["launch-rate"]) do core.progress(force, entry, recent) end
  end
  if active.legendary then run("legendary", trackers.legendary.merge, active.legendary, core, force) end
  if active.bosses and trackers.bosses.merge then run("bosses", trackers.bosses.merge, active.bosses, core, force) end
end

events.on(defines.events.on_forces_merged, function(event)
  ensure_storage()
  local merged, force = pcall(force_progress.merge, storage.mxlr, event)
  if not merged then
    storage.mxlr.broken["force-merge"] = tostring(force)
    log(LOG .. "force merge stopped: " .. tostring(force))
    return
  end
  if force and enabled and registration_ok then
    run("force-merge", reconcile_force, force)
    for _, player in pairs(force.players) do replay(player) end
  end
end)

commands.add_command("paranoidal-achievements-status", "- Показать состояние отслеживания достижений скриптом и остановленные средства отслеживания.", function(command)
  local stopped = {}
  local failed = {}
  for name in pairs(storage.mxlr and storage.mxlr.broken or {}) do failed[name] = true end
  for name in pairs(static_failures) do failed[name] = true end
  for name in pairs(failed) do stopped[#stopped + 1] = name end
  table.sort(stopped)
  local names = {}
  for name in pairs(active) do names[#names + 1] = name end
  local message = {"milestones.achievement_status", {enabled and registration_ok and "milestones.status_on" or "milestones.status_off"},
    #names, #stopped > 0 and table.concat(stopped, ", ") or "-", setup_error or "-"}
  local player = command.player_index and game.get_player(command.player_index)
  if player then player.print(message) else log(message) end
end)

local function record_static_failures()
  for name, reason in pairs(static_failures) do storage.mxlr.broken[name] = reason end
end

function M.on_init()
  ensure_storage()
  record_static_failures()
  read_setting()
  -- In a save that existed before this mod, earlier deaths are unknown.
  for _, player in pairs(game.players) do
    local data = core.player_data(player.index)
    data.deaths = data.deaths or 0
    data.deaths_known = game.tick == 0
  end
  setup_trackers()
  register_custom()
end

function M.on_load()
  read_setting()
  register_custom()
end

function M.on_configuration_changed()
  ensure_storage()
  read_setting()
  storage.mxlr.broken = {}
  record_static_failures()
  setup_trackers()
  register_custom()
end

events.on(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting == SETTING then
    read_setting()
    if not enabled then
      -- Even a pause contained entirely between two samples interrupts a streak.
      local world = core.world()
      world.storm_first, world.storm_last, world.storms = nil, nil, nil
      world.last_daytime, world.night_tick = nil, nil
      for _, data in pairs(storage.mxlr.forces) do data.quiet_sky = nil end
      for _, data in pairs(storage.mxlr.players) do data.last_position = nil end
    end
    if enabled and registration_ok then
      for _, force in ipairs(core.player_forces()) do run("force-merge", reconcile_force, force) end
      for _, player in pairs(game.connected_players) do replay(player) end
    end
  end
end)

return M
