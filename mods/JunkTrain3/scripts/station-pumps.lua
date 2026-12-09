local station_pumps = {}
local pump_name = "scrap-fluid-pump"
local status_key = "junktrain-status.wagon-only"

local function stopped_wagon(surface, rail, seen)
  local id = seen and rail.unit_number
  if id and seen[id] ~= nil then return seen[id] end
  for _, wagon in pairs(surface.find_entities_filtered({area = rail.bounding_box, type = "fluid-wagon"})) do
    local train = wagon.train
    if train and train.speed == 0 then
      if id then seen[id] = true end
      return true
    end
  end
  if id then seen[id] = false end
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
      else
        output_connected = true
      end
      if input_connected and output_connected then return false end
    end
  end
  -- A train next to two ground connections must never enable pipeline transfer.
  if input_connected == output_connected then return false end

  local targets = output_connected and pump.pump_input_rail_targets or pump.pump_output_rail_targets
  for _, rail in pairs(targets) do
    if stopped_wagon(pump.surface, rail, seen) then return true end
  end
  return false
end

local function update(pump, seen)
  local disabled = not has_wagon_target(pump, seen)
  if pump.disabled_by_script ~= disabled then pump.disabled_by_script = disabled end
  local status = pump.custom_status
  local own_status = status and type(status.label) == "table" and status.label[1] == status_key
  if disabled and not own_status then
    pump.custom_status = {diode = defines.entity_status_diode.yellow, label = {status_key}}
  elseif not disabled and own_status then
    pump.custom_status = nil
  end
end

function station_pumps.sync_tick()
  local pumps = storage.station_pumps
  -- A save without the registry still gets its first-tick discovery.
  script.on_event(defines.events.on_tick, (not pumps or next(pumps)) and station_pumps.on_tick or nil)
end

function station_pumps.on_built(event)
  local entity = event.entity or event.destination
  if not (entity and entity.valid) then return end
  if entity.name == pump_name then
    local pumps = storage.station_pumps
    if not pumps then station_pumps.rebuild(); return end
    local was_empty = not next(pumps)
    pumps[entity.unit_number] = entity
    update(entity)
    if was_empty then station_pumps.sync_tick() end
  elseif entity.fluids_count > 0 then
    -- A newly attached ground port must disable the pump before this tick's transfer.
    local box = entity.bounding_box
    for _, pump in pairs(entity.surface.find_entities_filtered({
      name = pump_name,
      area = {{box.left_top.x - 2, box.left_top.y - 2}, {box.right_bottom.x + 2, box.right_bottom.y + 2}},
    })) do
      update(pump)
    end
  end
end

function station_pumps.rebuild()
  storage.station_pumps = {}
  for _, surface in pairs(game.surfaces) do
    for _, pump in pairs(surface.find_entities_filtered({name = pump_name})) do
      storage.station_pumps[pump.unit_number] = pump
      update(pump)
    end
  end
  station_pumps.sync_tick()
end

function station_pumps.on_tick()
  local pumps = storage.station_pumps
  if not pumps then return station_pumps.rebuild() end
  local first = next(pumps)
  local seen = first and next(pumps, first) and {} -- one synchronous callback; no cached answer across ticks
  for id, pump in pairs(pumps) do
    if pump.valid then update(pump, seen) else pumps[id] = nil end
  end
  if not next(pumps) then station_pumps.sync_tick() end
end

return station_pumps
