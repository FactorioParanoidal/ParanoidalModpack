-- Droid counter: a constant combinator that outputs (written only when a number changes):
--   the item signal of every droid kind      droids of that kind (all ranks)
--   "Droids alive"                           all droids of the force
--   "Squads hunting / fighting / gathering / recalled / patrolling"   squads in that state
--   "Droids waiting to deploy"               finished deploy crafts waiting for room
--   "Alarm"                                  1 while squads respond to a destroyed building
-- Garrisons are counted in "Droids alive" only.
local shared = require("lib.shared")
local Squad = require("script.squad")
local droids = require("script.droids")
local queue = require("script.deployments")
local state = require("script.state")

local circuit = {}

local HUNTING, FIGHTING, GATHERING, RECALLED, PATROLLING, PENDING, ALARM =
  "signal-droid-squads-hunting", "signal-droid-squads-fighting", "signal-droid-squads-gathering",
  "signal-droid-squads-recalled", "signal-droid-squads-patrolling", "signal-droid-pending", "signal-droid-alarm"

-- squad status -> signal
local STATUS_SIGNAL = {
  hunt = HUNTING, ["qrf-return"] = HUNTING,
  fight = FIGHTING, qrf = FIGHTING,
  gather = GATHERING, retreat = GATHERING,
  hold = RECALLED,
  patrol = PATROLLING,
}

local function write_counter(counter, filters)
  local behavior = counter.get_or_create_control_behavior()
  if not behavior then return end
  -- Never publish automatic counts into a shared logistic group. Select
  -- the first ungrouped manual section, leaving every named group intact.
  local section
  for i = 1, behavior.sections_count do
    local candidate = behavior.get_section(i)
    if candidate and candidate.is_manual and candidate.group == "" then
      section = candidate
      break
    end
  end
  section = section or behavior.add_section()
  if section and section.is_manual then section.filters = filters end
end

-- One pass across all deployers until the next counter write. Read live force
-- ownership only for nonempty queues, including machines awaiting removal.
local function pending_by_force()
  local pending = {}
  for _, record in pairs(storage.spawners) do
    local n = queue.size(record)
    if n > 0 and record.entity.valid then
      local index = record.entity.force.index
      pending[index] = (pending[index] or 0) + n
    end
  end
  return pending
end

--- Current values of the counter signals of a force: name -> number.
function circuit.values(fd, pending)
  local force = fd.force
  local values = {}
  local alive = 0
  for _, kind in pairs(droids.kinds) do
    local n = 0
    for _, name in pairs(droids.names_of_kind[kind.unit]) do
      n = n + force.get_entity_count(name)
    end
    values[kind.unit] = n
    alive = alive + n
  end
  values[shared.alive_signal] = alive
  for _, signal in pairs({HUNTING, FIGHTING, GATHERING, RECALLED, PATROLLING, PENDING, ALARM}) do
    values[signal] = 0
  end
  for _, squad in pairs(fd.squads) do
    local status = Squad.status(squad)
    local signal = STATUS_SIGNAL[status]
    if signal then values[signal] = values[signal] + 1 end
    if status == "qrf" then values[ALARM] = 1 end
  end
  values[PENDING] = (pending or pending_by_force())[force.index] or 0
  return values
end

--- Writes the counters of a force when a number changed (each written slot raises an event for
--- every mod listening to logistic slot changes).
function circuit.update_counters(fd, pending)
  if next(fd.counters) == nil then return pending end
  pending = pending or pending_by_force()
  local values = circuit.values(fd, pending)
  local old = fd.counter_values
  local changed = fd.counters_dirty or next(old) == nil
  for name, n in pairs(values) do
    if old[name] ~= n then
      changed = true
      break
    end
  end
  if not changed then
    for name in pairs(old) do
      if values[name] == nil then changed = true; break end
    end
  end
  fd.counter_values = values
  -- Ownership can change without changing any of the signal values.
  for number, counter in pairs(fd.counters) do
    if not counter.valid then
      fd.counters[number] = nil
    elseif counter.force ~= fd.force then
      state.bind_structure(counter, Squad.MODE.assemble)
    end
  end
  if not changed or not next(fd.counters) then return pending end
  -- Do not carry totals across synchronous slot events raised below.
  fd.counters_dirty = false

  local filters = {}
  for _, s in pairs(shared.signals) do
    filters[#filters + 1] = {value = {type = "virtual", name = s.name, quality = "normal"}, min = values[s.name]}
  end
  for _, kind in pairs(droids.kinds) do
    local n = values[kind.unit]
    if n > 0 then
      filters[#filters + 1] = {value = {type = "item", name = kind.unit, quality = "normal"}, min = n}
    end
  end
  for unit_number, counter in pairs(fd.counters) do
    if counter.valid and counter.force == fd.force then
      write_counter(counter, filters)
    elseif not counter.valid then
      fd.counters[unit_number] = nil
    end
  end
end

--- Periodic pass over the forces that use the mod.
function circuit.on_nth_tick()
  local pending
  for _, fd in pairs(storage.forces) do
    pending = circuit.update_counters(fd, pending)
  end
end

return circuit
