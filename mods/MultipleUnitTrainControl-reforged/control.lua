-- Multiple Unit Train Control Reforged: runtime.
--
-- Flow: a train is created (built, coupled, uncoupled, research, setting) -> queued -> on the next
-- ticks planner.plan decides the pairs -> if locomotives must change and the train may be touched
-- now, replace.batch swaps them, otherwise the train waits in storage.pending for a safe state ->
-- labels and the fuel link are updated for the resulting train.
local shared = require("shared")
local planner = require("script.planner")
local replace = require("script.replace")
local labels = require("script.labels")
local fuel = require("script.fuel")
local blueprint = require("script.blueprint")

local TRAINS_PER_TICK = 5
local CLEANUP_PERIOD = 3600
local PENDING_PERIOD = 300
local PENDING_LIMIT = 12
local CYBERSYN_DEPOT = 0 -- STATUS_D of Cybersyn: the train waits in its depot without a delivery

-- Train states in which a standing train may be rebuilt.
local SAFE_STATES = {
  [defines.train_state.wait_station] = true,
  [defines.train_state.wait_signal] = true,
  [defines.train_state.no_path] = true,
  [defines.train_state.no_schedule] = true,
  [defines.train_state.manual_control] = true,
  [defines.train_state.destination_full] = true,
}

-- Rails of both layers in reach of a locomotive: the engine would choose the layer of a created
-- carriage by itself, so such places are skipped until the train stands elsewhere.
local GROUND_RAILS = {"straight-rail", "half-diagonal-rail", "curved-rail-a", "curved-rail-b",
                      "legacy-straight-rail", "legacy-curved-rail"}
local UPPER_RAILS = {"elevated-straight-rail", "elevated-half-diagonal-rail", "elevated-curved-rail-a",
                     "elevated-curved-rail-b", "rail-ramp"}
local LAYER_RADIUS = 2.5 -- about half a locomotive; a parallel track 4 tiles away is not counted

local ticking = false

---------------------------------------------------------------------------------------------------
-- Mode

local function mode_of(force)
  local mode = settings.global[shared.setting_mode].value
  if mode == "off" then return "off" end
  if mode == "always" then return "advanced" end
  local technologies = force.technologies
  local wireless, basic = technologies[shared.tech_wireless], technologies[shared.tech_basic]
  if wireless and wireless.researched then return "advanced" end
  if basic and basic.researched then return "basic" end
  return "off"
end

local function update_technologies(force)
  local enabled = settings.global[shared.setting_mode].value == "research"
  for _, target in pairs(force and {force} or game.forces) do
    for _, name in ipairs({shared.tech_basic, shared.tech_wireless}) do
      local technology = target.technologies[name]
      if technology then technology.enabled = enabled end
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Safety

local function cybersyn_busy(train)
  local interface = remote.interfaces["cybersyn"]
  if not interface then return false end
  if interface.can_swap_locomotives then
    return remote.call("cybersyn", "can_swap_locomotives", train) ~= true
  end
  -- Older Cybersyn versions. A missing train (depth 2) is not dispatched. A known train without a
  -- status (depth 3) is not proof of a depot stop.
  if not interface.read_global then return true end
  local status, depth = remote.call("cybersyn", "read_global", "trains", train.id, "status")
  if status == nil then return depth ~= 2 end
  return status ~= CYBERSYN_DEPOT
end

local function ambiguous_layer(entity)
  local surface, position = entity.surface, entity.position
  return surface.count_entities_filtered({type = GROUND_RAILS, position = position, radius = LAYER_RADIUS, limit = 1}) > 0
     and surface.count_entities_filtered({type = UPPER_RAILS, position = position, radius = LAYER_RADIUS, limit = 1}) > 0
end

local function clear_to_swap(entry)
  local entity = entry.entity
  return entity.valid and not entity.to_be_deconstructed() and not entity.to_be_upgraded()
    and not ambiguous_layer(entity) and replace.compatible(entity, entry.name)
end

local function idle(train)
  if not (train.valid and train.speed == 0 and SAFE_STATES[train.state]) or cybersyn_busy(train) then return false end
  return train.valid and train.speed == 0 and SAFE_STATES[train.state]
end

local function can_replace(train, list)
  if not idle(train) then return false end
  for _, entry in ipairs(list) do
    if not clear_to_swap(entry) then return false end
  end
  return true
end

-- A replacement creates a new train ID. A listener may have taken that train
-- over, changed the mode or placed a mark on the next locomotive.
local function continue_batch(train, entry, mode)
  return idle(train) and clear_to_swap(entry) and mode_of(entry.entity.force) == mode
end

---------------------------------------------------------------------------------------------------
-- Train processing

local function process(train)
  if not (train and train.valid) then return end
  local carriages = train.carriages
  if not carriages[1] then return end
  local mode = mode_of(carriages[1].force)
  local plan = planner.plan(train, mode, carriages)
  if #plan.replace > 0 then
    if can_replace(train, plan.replace) then
      local result, complete, deferred = replace.batch(train, plan.replace, continue_batch, mode, cybersyn_busy)
      if not (result and result.valid) then return end
      train = result
      carriages = train.carriages
      if not carriages[1] then return end
      plan = planner.plan(train, mode_of(carriages[1].force), carriages)
      -- A self-raised train-created event may already have queued the fallback.
      -- Do not destroy/rebuild it every tick when the target is impossible.
      if #plan.replace > 0 or not complete then
        local id = train.id
        storage.queue[id], storage.pending[id] = nil, train
        storage.hold = storage.hold or {}
        -- A fresh dispatch or setting change is not a failed rebuild.
        -- Pending polling can wake this train even if its state never changes.
        storage.hold[id] = not deferred or nil
      end
    elseif train.valid then
      storage.pending[train.id] = train
    else
      return
    end
  end
  -- Pending trains can still lose their last installed pair (e.g. mode change).
  labels.apply(train, plan.labels, carriages)
  if plan.linked then fuel.link(train) else fuel.unlink(train.id) end
end

local on_tick

local function sync_ticking()
  local wanted = next(storage.queue) ~= nil
  if wanted ~= ticking then
    ticking = wanted
    script.on_event(defines.events.on_tick, wanted and on_tick or nil)
  end
end

on_tick = function()
  -- Take a snapshot before the first destroy/build event. Events raised by a
  -- replacement may schedule neighbours but cannot re-enter this tick's batch.
  local batch = {}
  for _ = 1, TRAINS_PER_TICK do
    local id, train = next(storage.queue)
    if not id then break end
    storage.queue[id] = nil
    batch[#batch + 1] = train
  end
  for _, train in ipairs(batch) do process(train) end
  sync_ticking()
end

local function enqueue(train)
  if train and train.valid then
    storage.queue[train.id] = train
    if storage.pending_cursor == train.id and storage.pending[train.id] then
      storage.pending_cursor = next(storage.pending, train.id)
    end
    storage.pending[train.id] = nil
    if storage.hold then storage.hold[train.id] = nil end
  end
end

local function enqueue_all(force)
  for _, train in pairs(game.train_manager.get_trains(force and {force = force} or {})) do enqueue(train) end
  sync_ticking()
end

local function forget(id)
  if not id then return end
  storage.queue[id] = nil
  if storage.pending_cursor == id and storage.pending[id] then storage.pending_cursor = next(storage.pending, id) end
  storage.pending[id] = nil
  if storage.hold then storage.hold[id] = nil end
  fuel.unlink(id)
end

local function cleanup()
  for _, list in pairs({storage.queue, storage.pending, storage.linked}) do
    for id, train in pairs(list) do
      if not train.valid then forget(id) end
    end
  end
  labels.cleanup()
end

---------------------------------------------------------------------------------------------------
-- Registration

local function fuel_tick()
  fuel.tick(mode_of)
end

local function register_dynamic()
  -- Settings changes can arrive during an active batch. Mirror both edges
  -- explicitly instead of forgetting that a handler is already registered.
  ticking = next(storage.queue) ~= nil
  script.on_event(defines.events.on_tick, ticking and on_tick or nil)
  script.on_nth_tick(fuel.PERIOD, settings.global[shared.setting_fuel].value and fuel_tick or nil)
end

local function init_storage()
  storage.queue = storage.queue or {}      -- train id -> LuaTrain, processed on the next ticks
  storage.pending = storage.pending or {}  -- train id -> LuaTrain, waits for a safe state
  storage.linked = storage.linked or {}    -- train id -> LuaTrain with an MU pair (shared fuel)
  storage.labels = storage.labels or {}    -- locomotive unit_number -> render object id
  storage.linked_count = table_size(storage.linked)
  storage.hold = {}                        -- failed rebuilds: explicit wake only
  storage.pending_cursor = nil
end

script.on_init(function()
  init_storage()
  update_technologies()
  register_dynamic()
  enqueue_all()
end)

script.on_load(register_dynamic)

script.on_configuration_changed(function()
  init_storage()
  update_technologies()
  register_dynamic()
  enqueue_all()
  labels.refresh_audience()
end)

script.on_event(defines.events.on_train_created, function(event)
  forget(event.old_train_id_1)
  forget(event.old_train_id_2)
  enqueue(event.train)
  sync_ticking()
end)

local function wake_pending(train)
  if train and train.valid and storage.pending[train.id] and train.speed == 0 and SAFE_STATES[train.state] then
    enqueue(train)
    sync_ticking()
  end
end

script.on_event(defines.events.on_train_changed_state, function(event) wake_pending(event.train) end)
-- A parked train can lose the interrupt or obsolete rail that made the
-- schedule unsafe without moving. Schedule events never perform a swap.
script.on_event(defines.events.on_train_schedule_changed, function(event)
  local train = event.train
  if train and train.valid and (event.player_index or not (storage.hold and storage.hold[train.id])) then
    wake_pending(train)
  end
end)

-- A dispatcher can release a stationary train, or a nearby ramp disappear,
-- without any train state event. Inspect a bounded slice, not all trains.
local function pending_tick()
  local pending, hold = storage.pending, storage.hold
  local id = storage.pending_cursor
  if not id or not pending[id] then id = next(pending) end
  if not id then storage.pending_cursor = nil; return end
  local first = id
  local deferred = {}
  for _ = 1, PENDING_LIMIT do
    local train = pending[id]
    if not train.valid or not (hold and hold[id]) and train.speed == 0 and SAFE_STATES[train.state] then
      deferred[#deferred + 1] = id
    end
    id = next(pending, id) or next(pending)
    if id == first then break end
  end
  -- Save the next *surviving* request. If the cursor itself is about to be
  -- woken, a fallback to next(pending) can starve the tail under churn.
  storage.pending_cursor = id
  for _, key in ipairs(deferred) do
    local train = pending[key]
    if key == storage.pending_cursor then storage.pending_cursor = next(pending, key) end
    if train.valid then enqueue(train) else forget(key) end
  end
  sync_ticking()
end
script.on_nth_tick(PENDING_PERIOD, pending_tick)

-- A stationary train need not change state when its last planner mark is removed.
-- Only enqueue here; process() rechecks every safety condition before touching stock.
local function mark_cancelled(event)
  local entity = event.entity
  if entity and entity.valid then wake_pending(entity.train) end
end
local locomotive_filter = {{filter = "type", type = "locomotive"}}
script.on_event(defines.events.on_cancelled_deconstruction, mark_cancelled, locomotive_filter)
script.on_event(defines.events.on_cancelled_upgrade, mark_cancelled, locomotive_filter)

local function on_research(event)
  local name = event.research.name
  if name == shared.tech_basic or name == shared.tech_wireless then enqueue_all(event.research.force) end
end
script.on_event(defines.events.on_research_finished, on_research)
script.on_event(defines.events.on_research_reversed, on_research)
script.on_event(defines.events.on_technology_effects_reset, function(event)
  if settings.global[shared.setting_mode].value == "research" then enqueue_all(event.force) end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting == shared.setting_mode then
    update_technologies()
    enqueue_all()
  elseif event.setting == shared.setting_fuel then
    register_dynamic()
  elseif event.setting == shared.setting_labels then
    labels.refresh_audience(event)
  end
end)

script.on_event(defines.events.on_force_created, function(event) update_technologies(event.force) end)
script.on_event({defines.events.on_forces_merged, defines.events.on_force_reset}, function(event)
  local force = event.destination or event.force
  update_technologies(force)
  enqueue_all(force)
  labels.refresh_audience()
end)
script.on_event(defines.events.on_player_removed, labels.refresh_audience)
script.on_event(defines.events.on_player_joined_game, labels.refresh_audience)
script.on_event(defines.events.on_player_changed_force, labels.refresh_audience)

script.on_event(defines.events.on_object_destroyed, function(event)
  if event.type == defines.target_type.entity and event.useful_id then labels.forget(event.useful_id) end
end)

script.on_event(defines.events.on_player_setup_blueprint, blueprint.on_setup)
script.on_event(defines.events.on_player_configured_blueprint, blueprint.on_configured)

script.on_nth_tick(CLEANUP_PERIOD, cleanup)
