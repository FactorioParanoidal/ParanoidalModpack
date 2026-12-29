local station_pumps = {}
local pump_name = "scrap-fluid-pump"
local status_key = "junktrain-status.wagon-only"

local function occupies(train, rail, id, seen)
  -- A single pump or an unnumbered target cannot reuse a train index.
  if not (seen and id) then
    for _, track in pairs(train.get_rails()) do
      if track.valid and (id and track.unit_number == id or not id and track == rail) then return true end
    end
    return false
  end

  local trains = seen.trains
  if not trains then trains = {}; seen.trains = trains end
  local train_id = train.id
  local occupied = trains[train_id]
  if not occupied then
    occupied = {}
    for _, track in pairs(train.get_rails()) do
      local number = track.valid and track.unit_number
      if number then occupied[number] = true end
    end
    trains[train_id] = occupied
  end
  return occupied[id]
end

-- A bounding-box intersection alone also sees wagons on a crossing or another
-- rail layer. Only the engine decides whether it can actually attach the pump.
local function stopped_wagon(pump, rail, seen)
  if not (rail and rail.valid) then return false end
  local id = rail.unit_number
  if seen and id then
    -- Numeric keys cache both rail outcomes for this sweep; trains is lazy.
    if seen[id] ~= nil then return seen[id] end
    seen[id] = false
  end
  if rail.trains_in_block == 0 then return false end
  for _, wagon in pairs(pump.surface.find_entities_filtered({area = rail.bounding_box, type = "fluid-wagon"})) do
    local train = wagon.train
    if train and train.valid and train.speed == 0 and occupies(train, rail, id, seen) then
      if seen and id then seen[id] = true end
      return true
    end
  end
  return false
end

local function has_wagon_target(pump, seen)
  local input_connected, output_connected = false, false
  local connections = pump.get_fluid_box_pipe_connections(1)
  if not connections then return false end
  for _, connection in pairs(connections) do
    local target = connection.target
    if target and target.valid then
      if connection.flow_direction == "input" then
        input_connected = true
      elseif connection.flow_direction == "output" then
        output_connected = true
      else
        return false -- A bidirectional ground port cannot prove wagon-only transfer.
      end
      if input_connected and output_connected then return false end
    end
  end
  -- A train next to two ground connections must never enable pipeline transfer.
  if input_connected == output_connected then return false end

  local targets = output_connected and pump.pump_input_rail_targets or pump.pump_output_rail_targets
  if not targets then return false end
  for _, rail in pairs(targets) do
    if stopped_wagon(pump, rail, seen) then return true end
  end
  return false
end

local function update(pump, seen)
  local disabled = not has_wagon_target(pump, seen)
  local status = pump.custom_status
  local own_status = status and type(status.label) == "table" and status.label[1] == status_key
  local id = pump.unit_number
  local locks = storage.station_pump_locks
  if not locks then locks = {}; storage.station_pump_locks = locks end
  if disabled then
    if not pump.disabled_by_script then
      pump.disabled_by_script = true
      locks[id] = true
    elseif own_status then
      locks[id] = true -- pre-registry save or clone with our existing status
    end
    if locks[id] and not status then
      pump.custom_status = {diode = defines.entity_status_diode.yellow, label = {status_key}}
    end
  else
    -- Never clear a pre-existing script disable or replace another mod's status.
    if (locks[id] or own_status) and pump.disabled_by_script then pump.disabled_by_script = false end
    locks[id] = nil
    if own_status then pump.custom_status = nil end
  end
end

function station_pumps.sync_tick()
  local pumps = storage.station_pumps
  -- A save without the registry still gets its first-tick discovery.
  script.on_event(defines.events.on_tick, (not pumps or next(pumps)) and station_pumps.on_tick or nil)
end

function station_pumps.on_built(event)
  local entity = event.destination or event.entity
  if not (entity and entity.valid) then return end
  if entity.name == pump_name then
    local pumps = storage.station_pumps
    if not pumps then station_pumps.rebuild(); return end
    local was_empty = not next(pumps)
    local id = entity.unit_number
    local source, locks = event.source, storage.station_pump_locks
    -- Cloning also copies a disabled pump. Its status may have been supplied
    -- by another mod, so use the exact source's lock rather than its label.
    if source and source.valid and source.name == pump_name and pumps[source.unit_number] == source
        and locks and locks[source.unit_number] and entity.disabled_by_script then
      locks[id] = true
    end
    pumps[id] = entity
    update(entity)
    if was_empty then station_pumps.sync_tick() end
  elseif storage.station_pumps and next(storage.station_pumps) and entity.fluids_count > 0 then
    -- A newly attached ground port must disable the pump before this tick's transfer.
    local box = entity.bounding_box
    local nearby = entity.surface.find_entities_filtered({
      name = pump_name,
      area = {{box.left_top.x - 2, box.left_top.y - 2}, {box.right_bottom.x + 2, box.right_bottom.y + 2}},
    })
    local seen = #nearby > 1 and {} or nil
    for _, pump in pairs(nearby) do update(pump, seen) end
  end
end

function station_pumps.rebuild()
  local previous = storage.station_pump_locks or {}
  storage.station_pump_locks = {}
  storage.station_pumps = {}
  for _, surface in pairs(game.surfaces) do
    local seen = {}
    for _, pump in pairs(surface.find_entities_filtered({name = pump_name})) do
      local id = pump.unit_number
      storage.station_pumps[id] = pump
      storage.station_pump_locks[id] = previous[id]
      update(pump, seen)
    end
  end
  station_pumps.sync_tick()
end

function station_pumps.on_tick()
  local pumps = storage.station_pumps
  if not pumps then return station_pumps.rebuild() end
  local first = next(pumps)
  local seen = first and next(pumps, first) and {} -- this callback only
  for id, pump in pairs(pumps) do
    if pump.valid then
      update(pump, seen)
    else
      pumps[id] = nil
      if storage.station_pump_locks then storage.station_pump_locks[id] = nil end
    end
  end
  if not next(pumps) then station_pumps.sync_tick() end
end

return station_pumps
