-- Persistent state (storage) layout and per-force data.
--
-- storage.schema         schema version; a different version means a fresh start (no migrations)
-- storage.forces         force index -> force data (created lazily, only for forces that use the mod)
-- storage.squads         squad id -> squad (see script/squad.lua)
-- storage.next_squad_id
-- storage.buckets        [1..BUCKETS] -> set of squad ids updated on that tick of the cycle
-- storage.bucket_sizes   [1..BUCKETS] -> number of squads in the bucket
-- storage.units          unit_number -> droid LuaEntity (every droid the mod knows about)
-- storage.unit_squad     unit_number -> squad id
-- storage.groups         unit group unique_id -> squad id
-- storage.structures     unit_number -> {kind = "assemblers"|"stations"|"counters"|"loot", force = index}
-- storage.spawners       unit_number -> spawner record (round robin, see script/spawners.lua)
-- storage.spawner_count, storage.spawner_cursor, storage.spawner_budget
-- storage.spawner_cursor_pending: cursor is the next key to visit, not the last key visited
-- storage.selection      player index -> {squad = id, objects = {LuaRenderObject}}
-- storage.windows        player index -> true while the army window is open
-- storage.kills          unit_number -> enemies killed by the droid (script/ranks.lua)
-- storage.mines, storage.mine_tick   unit_number -> land mines a miner carries, its next mine tick
-- storage.hover          player index -> text over the droid the player points at
-- storage.pods           pod unit_number -> squad waiting to land (script/pods.lua)
-- storage.pod_prebuild   player index -> tags of the pod the player is placing
-- storage.territories    force index -> surface index -> base chunks for patrols (script/territory.lua)
-- storage.rally_pick     player index -> assembler unit_number whose rally point the player is setting
local shared = require("lib.shared")
local config = require("script.config")

local state = {}

state.SCHEMA = 3

--- Fresh state. Anything left from another schema (or the original mod) is dropped.
function state.init()
  for key in pairs(storage) do
    -- These are undelivered items, not live squads or scheduler state.
    if key ~= "undelivered_returns" then storage[key] = nil end
  end
  rendering.clear(script.mod_name) -- selection marks of the dropped state
  storage.schema = state.SCHEMA
  storage.forces = {}
  storage.squads = {}
  storage.next_squad_id = 1
  storage.buckets = {}
  storage.bucket_sizes = {}
  for i = 1, config.BUCKETS do
    storage.buckets[i] = {}
    storage.bucket_sizes[i] = 0
  end
  storage.units = {}
  storage.unit_squad = {}
  storage.groups = {}
  storage.structures = {}
  storage.spawners = {}
  storage.spawner_count = 0
  storage.spawner_cursor = nil
  storage.spawner_budget = 0
  storage.selection = {}
  storage.windows = {}
  storage.kills = {}
  storage.mines = {}
  storage.mine_tick = {}
  storage.hover = {}
  storage.pods = {}
  storage.pod_prebuild = {}
  storage.territories = {}
  storage.territory_turn = 0
  storage.rally_pick = {}
end

--- Force data, created on first use.
--- squads          squad id -> squad
--- assemblers      unit_number -> droid assembler
--- stations        unit_number -> guard station
--- station_squad   station unit_number -> squad id of its garrison
--- counters        unit_number -> droid counter
--- loot_chest      (one per force)
--- thresholds      hunt_size / retreat_size / hunt_range set in the army window
--- counter_values  last values written to the droid counters
--- retreats        assembler unit_number -> set of squad ids retreating there
--- threats         assembler unit_number -> {tick, enemy, distance} (keep-radius-clear targeting)
function state.force_data(force)
  local data = storage.forces[force.index]
  if not data then
    local thresholds = {}
    for key, spec in pairs(shared.thresholds) do
      thresholds[key] = spec.default
    end
    data = {
      force = force,
      squads = {},
      assemblers = {},
      stations = {},
      station_squad = {},
      counters = {},
      loot_chest = nil,
      thresholds = thresholds,
      counter_values = {},
      counters_dirty = true,
      retreats = {},
      threats = {},
      qrf_alert_tick = nil,
    }
    storage.forces[force.index] = data
  end
  return data
end

--- Registers a building of the mod.
function state.track_structure(entity, kind)
  local unit_number = entity.unit_number
  -- A second built notification must not replace a paid queue, increment
  -- the scheduler population, or restore default garrison settings.
  local previous = storage.structures[unit_number]
  if previous then
    previous.force = entity.force.index
    return
  end
  script.register_on_object_destroyed(entity)
  storage.structures[unit_number] = {kind = kind, force = entity.force.index}
  if kind == "assemblers" or kind == "stations" then
    local recipe, quality = entity.get_recipe()
    storage.spawners[unit_number] = {
      entity = entity,
      unit = recipe and shared.deploy_to_unit[recipe.name],
      quality = quality and quality.name or "normal",
      held = false,
      station = (kind == "stations"),
      surface = entity.surface,
      surface_index = entity.surface_index,
      position = entity.position,
      finished = entity.products_finished,
      event_accounting = state.deployment_events,
      pending = {},
      garrison = (kind == "stations") and shared.garrison.default or nil,
    }
    storage.spawner_count = storage.spawner_count + 1
  end
end

-- A guard station that vanished or changed hands no longer owns its old
-- garrison. Finish any response, then return to ordinary squad decisions.
function state.release_garrison(fd, unit_number, assemble_mode)
  local id = fd.station_squad[unit_number]
  fd.station_squad[unit_number] = nil
  local squad = id and fd.squads[id]
  if not squad or squad.station ~= unit_number then return end
  squad.station = nil
  if squad.qrf then squad.qrf.mode = assemble_mode else squad.mode = assemble_mode end
  squad.order.dirty = true
end

-- A script may assign a different force without raising a build event.
-- Preserve the record and round-robin key: only the force indices change.
function state.bind_structure(entity, assemble_mode)
  local number, force = entity.unit_number, entity.force
  local record = storage.structures[number]
  if not record or record.force == force.index then return false end
  local old, new = storage.forces[record.force], state.force_data(force)
  local kind = record.kind
  if kind == "loot" then
    if old and old.loot_chest == entity then old.loot_chest = nil end
    if not (new.loot_chest and new.loot_chest.valid) then new.loot_chest = entity end
  else
    if old then
      old[kind][number] = nil
      if kind == "stations" then
        state.release_garrison(old, number, assemble_mode)
      elseif kind == "assemblers" then
        old.retreats[number], old.threats[number] = nil, nil
      end
    end
    new[kind][number] = entity
    if kind == "counters" then new.counters_dirty = true end
  end
  record.force = force.index
  return true
end

--- Forgets a building (on destruction). Returns its structure record and spawner record.
function state.untrack_structure(unit_number)
  local record = storage.structures[unit_number]
  if not record then return nil end
  storage.structures[unit_number] = nil
  local spawner = storage.spawners[unit_number]
  if spawner then
    -- Keep the actual successor; it has not been serviced yet.
    if storage.spawner_cursor == unit_number then
      storage.spawner_cursor = next(storage.spawners, unit_number)
      storage.spawner_cursor_pending = true
    end
    storage.spawners[unit_number] = nil
    storage.spawner_count = storage.spawner_count - 1
  end
  return record, spawner
end

--- Registers a droid entity.
function state.track_unit(entity)
  local unit_number = entity.unit_number
  if storage.units[unit_number] then return false end
  script.register_on_object_destroyed(entity)
  storage.units[unit_number] = entity
  return true
end

return state
