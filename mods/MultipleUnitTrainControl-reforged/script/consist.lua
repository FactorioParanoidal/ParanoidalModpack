-- Identity and schedule are properties of the original consist, not of whichever
-- train number the last on_train_created event happened to report.
local M = {}
local compare = require("util").table.compare
local FRONT, BACK = defines.rail_direction.front, defines.rail_direction.back

function M.capture(train)
  local cars = train.carriages
  local positions = {}
  for i, car in ipairs(cars) do positions[car.unit_number] = i end
  local schedule = train.get_schedule()
  return {
    cars = cars, positions = positions, force = cars[1].force,
    surface = cars[1].surface, position = cars[1].position,
    group = train.group, records = schedule.get_records() or {},
    interrupts = schedule.get_interrupts() or {}, current = schedule.current,
    last_activity = schedule.tick_of_last_activity, manual = train.manual_mode,
  }
end

local function end_of(car, direction)
  local other, facing = car.get_connected_rolling_stock(direction)
  return {other = other, facing = facing}
end

-- Capture immediately before each removal: adjacent locomotives may already
-- have been replaced by this same batch.
function M.ends(car)
  return {[FRONT] = end_of(car, FRONT), [BACK] = end_of(car, BACK)}
end

local function matches(car, direction, expected)
  local other, facing = car.get_connected_rolling_stock(direction)
  return other == expected.other and (not other or facing == expected.facing)
end

function M.trim(car, ends)
  for _, direction in ipairs({FRONT, BACK}) do
    if not car.valid then return end
    if not matches(car, direction, ends[direction]) and car.get_connected_rolling_stock(direction) then
      car.disconnect_rolling_stock(direction)
    end
  end
end

function M.same_ends(car, ends)
  return car.valid and matches(car, FRONT, ends[FRONT]) and matches(car, BACK, ends[BACK])
end

-- Reversing the engine's front/back choice is harmless. Moving to a different
-- surface, coupling a stranger or losing a middle carriage invalidates the plan.
function M.whole(saved)
  local first = saved.cars[1]
  if not (first and first.valid) then return end
  local train = first.train
  if not (train and train.valid) then return end
  local current = train.carriages
  if #current ~= #saved.cars then return end
  local reversed = current[1] ~= first
  for index, car in ipairs(current) do
    if car ~= saved.cars[reversed and (#current - index + 1) or index]
        or car.force ~= saved.force or car.surface ~= saved.surface then return end
  end
  return train
end

-- Active interrupt records belong to the engine. Replaying them as ordinary
-- temporary stops loses their parent and their automatic removal semantics.
local function valid_stop(record, surface)
  local rail = record.rail
  return not rail or (rail.valid and rail.surface == surface)
end

-- A rail can disappear during a train-created callback, even when a group
-- retained no records at all. Refuse the next removal before entering the
-- branch that would have to replay this route on an empty train.
function M.can_rebuild(saved)
  for _, record in ipairs(saved.records) do
    if record.created_by_interrupt or not valid_stop(record, saved.surface) then return false end
  end
  for _, interrupt in ipairs(saved.interrupts) do
    for _, record in ipairs(interrupt.targets or {}) do
      if not valid_stop(record, saved.surface) then return false end
    end
  end
  return true
end

local function same_stop(a, b)
  return a and b and not a.created_by_interrupt and a.station == b.station and a.rail == b.rail
    and a.rail_direction == b.rail_direction and (not a.temporary) == (not b.temporary)
    and (a.allows_unloading ~= false) == (b.allows_unloading ~= false)
    and compare(a.wait_conditions or {}, b.wait_conditions or {})
end

local function stops_match(current, expected, surface)
  if #current ~= #expected then return false end
  for i, record in ipairs(current) do
    if not valid_stop(record, surface) or not same_stop(record, expected[i]) then return false end
  end
  return true
end

local function interrupts_match(current, saved)
  if #current ~= #saved.interrupts then return false end
  for i, interrupt in ipairs(current) do
    local before = saved.interrupts[i]
    if interrupt.name ~= before.name or (not interrupt.inside_interrupt) ~= (not before.inside_interrupt)
        or not compare(interrupt.conditions or {}, before.conditions or {})
        or not stops_match(interrupt.targets or {}, before.targets or {}, saved.surface) then return false end
  end
  return true
end

-- A split can drop temporary orders but must not be used to replace a newly
-- assigned route. Match the retained orders in sequence, including repeats.
local function missing_temporary(existing, saved)
  local missing, cursor = {}, 1
  for i, record in ipairs(saved.records) do
    if not valid_stop(record, saved.surface) then return end
    if same_stop(existing[cursor], record) then
      cursor = cursor + 1
    elseif record.temporary then
      missing[#missing + 1] = i
    else
      return
    end
  end
  if cursor > #existing then return missing end
end

-- A completely detached schedule can disappear with the old train. A surviving
-- schedule is evidence: compare it *before* joining a group (which writes it).
function M.recoverable(train, saved)
  if train.group and train.group ~= "" and train.group ~= saved.group then return false end
  local schedule = train.get_schedule()
  local records, interrupts = schedule.get_records() or {}, schedule.get_interrupts() or {}
  if #records > 0 and not missing_temporary(records, saved) then return false end
  if #interrupts > 0 and not interrupts_match(interrupts, saved) then return false end
  return M.can_rebuild(saved)
end

local function restore_schedule(train, saved, dispatched)
  local group = saved.group or ""
  if not M.recoverable(train, saved) then return false end
  local function owns_route()
    return train.valid and train.speed == 0 and (train.group or "") == group
      and M.whole(saved) == train and not dispatched(train)
  end
  local function route_intact(expected)
    if not owns_route() then return false end
    local schedule = train.get_schedule()
    return stops_match(schedule.get_records() or {}, expected or saved.records, saved.surface)
      and interrupts_match(schedule.get_interrupts() or {}, saved)
  end
  if group ~= "" and train.group ~= group then
    train.group = group
    if not owns_route() then return false end
  end
  local existing = train.get_schedule().get_records() or {}
  if group ~= "" then
    -- Never write the shared group's records or interrupts. Insert only lost
    -- member-specific stops, without deleting the ones the engine retained.
    local missing = missing_temporary(existing, saved)
    if not missing or not interrupts_match(train.get_schedule().get_interrupts() or {}, saved) then return false end
    for _, i in ipairs(missing) do
      local record = saved.records[i]
      if not valid_stop(record, saved.surface) or i > #existing + 1 then return false end
      local input = {}
      for key, value in pairs(record) do input[key] = value end
      input.index = {schedule_index = i}
      if train.get_schedule().add_record(input) ~= i then return false end
      table.insert(existing, i, record)
      if not route_intact(existing) then return false end
    end
  else
    -- Keep engine-retained records and interrupts in place. A listener can
    -- edit only the conditions at an unchanged station, or only an interrupt.
    if #existing ~= #saved.records then
      train.get_schedule().set_records(saved.records)
      if not owns_route() or not stops_match(train.get_schedule().get_records() or {}, saved.records, saved.surface) then return false end
    end
    local interrupts = train.get_schedule().get_interrupts() or {}
    if #interrupts == 0 and #saved.interrupts > 0 then
      if not M.recoverable(train, saved) then return false end
      train.get_schedule().set_interrupts(saved.interrupts)
    end
  end
  if not route_intact() then return false end
  local schedule = train.get_schedule()
  if saved.current and saved.current > 0 and saved.current <= #saved.records and schedule.current ~= saved.current then
    train.go_to_station(saved.current)
    if not route_intact() then return false end
  end
  if train.manual_mode ~= saved.manual then
    train.manual_mode = saved.manual
    if not route_intact() then return false end
  end
  if train.manual_mode ~= saved.manual then return false end
  if saved.current and saved.current > 0 and saved.current <= #saved.records and train.get_schedule().current ~= saved.current then return false end
  if saved.last_activity and #saved.records > 0 then train.get_schedule().tick_of_last_activity = saved.last_activity end
  return true
end

function M.restore(saved, dispatched)
  local train = M.whole(saved)
  if train and train.speed == 0 and not dispatched(train) and restore_schedule(train, saved, dispatched) then return train end
  if saved.force.valid and saved.surface.valid then
    saved.force.print({"mutc.consist-changed", saved.position.x, saved.position.y, saved.surface.name})
  end
  return nil
end

return M
