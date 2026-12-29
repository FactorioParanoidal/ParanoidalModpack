-- Overloaded Trains Simple Reforged.
--
-- Cargo inertia. The engine accelerates a train with a speed-independent tractive force against
-- the weight of its rolling stock only. Every positive speed increment is rescaled by
--   k = W / (W + M),   k >= minimum
-- where W is LuaTrain.weight and M is the cargo mass: item stacks as fractions of a full slot
-- times the full-slot weight, plus fluid amount times the per-unit fluid weight. The train then
-- accelerates as if its inertia were W + M; more locomotives raise both the force and W, so the
-- start of a heavy train is already limited by its locomotives - no separate adhesion term.
--
-- Curves. A train may pass curved rails at no more than a share of its own current top speed.
-- Automatic trains read the curves ahead from their path (scanned incrementally, only as far as
-- needed); manual and path-less trains look ahead along the rails every WALK_PERIOD ticks. The
-- train slows down before the curve with a share of its own braking ability and keeps the limit
-- until its last carriage has left the curve.
--
-- Both effects only ever lower a speed the engine has just produced, and are combined into a
-- single write per train and tick. Engine braking and top speed are never touched.
--
-- Scheduling. Every tracked train has one due tick in a timing wheel: accelerating loaded trains
-- and trains inside or close to a curve are processed every tick; other moving trains sleep as
-- long as the next curve and the cargo correction allow (at most MAX_SLEEP / COLD_PERIOD ticks).
-- Waiting automatic trains cost nothing and are re-armed by on_train_changed_state.

local HOT_PATIENCE = 10       -- ticks without a real speed gain before a loaded train is sampled
local COLD_PERIOD = 30        -- loaded or manual trains are checked at least this often
local MAX_SLEEP = 60          -- moving trains are checked at least this often (path changes)
local DEPART_PERIOD = 5       -- automatic train standing on its path, about to depart
local WALK_PERIOD = 10        -- path-less trains look along the rails this often
local MAX_WALK_STEPS = 400    -- rails per look-ahead walk
local MARGIN = 8              -- tiles: rail granularity and the curve geometry beyond rail centres
local CURVE_BRAKING = 0.5     -- share of the train's full braking used to slow down for a curve
local ACCEL_BOUND = 0.005     -- generous bound of the engine speed gain per tick (tiles/tick^2)
local CLOSE_SHARE = 0.97      -- above this share of the allowed speed a train is checked each tick
-- Speed gain per tick (tiles/tick, about 0.13 km/h per second) below which a train counts as
-- cruising: near the air-resistance limit the engine keeps adding ever smaller gains.
local GROWTH_EPSILON = 1e-5
local KMH = 216               -- tiles/tick -> km/h
local ALERT_ICON = { type = "virtual", name = "signal-alert" }
local panel = require("script.panel")
local CARGO_PERIOD = 180 -- sparse resampling on acceleration, not an inventory scan of every train

local train_state = defines.train_state
local CARGO_INVENTORY = defines.inventory.cargo_wagon
local FRONT = defines.rail_direction.front
local BACK = defines.rail_direction.back

-- Automatic trains in these states stand still and can only move after a state change event.
local WAITING = {
  [train_state.wait_station] = true,
  [train_state.wait_signal] = true,
  [train_state.no_path] = true,
  [train_state.no_schedule] = true,
  [train_state.destination_full] = true,
}
local MANUAL_STATE = {
  [train_state.manual_control] = true,
  [train_state.manual_control_stop] = true,
}
local CURVE_TYPES = {
  ["curved-rail-a"] = true,
  ["curved-rail-b"] = true,
  ["elevated-curved-rail-a"] = true,
  ["elevated-curved-rail-b"] = true,
  ["legacy-curved-rail"] = true,
}

local floor, sqrt, huge = math.floor, math.sqrt, math.huge
local PATH_MODE, WALK_MODE = 1, 2

-- Settings cache: read on init/load/setting change, never per train per tick.
local slot_weight, fluid_weight, minimum_factor, curve_share, curves_on
local function read_settings()
  local global_settings = settings.global
  slot_weight = global_settings["otsr-slot-weight"].value
  fluid_weight = global_settings["otsr-fluid-weight"].value
  minimum_factor = global_settings["otsr-minimum-acceleration"].value
  curve_share = global_settings["otsr-curve-speed"].value
  curves_on = curve_share < 1
end

-- Prototype-derived caches (deterministic, rebuilt on demand, never stored).
local slot_share_cache = {}
local function slot_share(name)
  local share = slot_share_cache[name]
  if not share then
    local prototype = prototypes.item[name]
    share = prototype and 1 / prototype.stack_size or 1
    slot_share_cache[name] = share
  end
  return share
end

local carriage_cache = {}
local function carriage_info(name)
  local info = carriage_cache[name]
  if not info then
    local prototype = prototypes.entity[name]
    info = {
      brake = prototype.braking_force or 0,
      length = (prototype.joint_distance or 4) + (prototype.connection_distance or 3),
    }
    carriage_cache[name] = info
  end
  return info
end

local function measure_fluid(train)
  -- No temperature or identity is needed by the mass model. Let the engine
  -- sum the train's fluids rather than materialising a dictionary on every gain.
  return train.get_fluid_count()
end

-- Cargo as full-slot equivalents (quality does not change stack size) and total fluid amount.
local function measure(train, weighted_only)
  local slots, cargo_capable = 0, false
  -- A zero weight removes the corresponding API walk from the simulation,
  -- not from the panel, command or remote interface's physical load report.
  if not weighted_only or slot_weight > 0 then
    local wagons = train.cargo_wagons
    if weighted_only then cargo_capable = minimum_factor < 1 and #wagons > 0 end
    for _, wagon in pairs(wagons) do
      local inventory = wagon.get_inventory(CARGO_INVENTORY)
      if inventory and not inventory.is_empty() then
        for _, stack in pairs(inventory.get_contents()) do
          slots = slots + stack.count * slot_share(stack.name)
        end
      end
    end
  end
  return slots, weighted_only and fluid_weight == 0 and 0 or measure_fluid(train), cargo_capable
end

-- Returns the applied factor, the unclamped factor and the cargo mass.
local function factor_for(weight, slots, fluid)
  local mass = slots * slot_weight + fluid * fluid_weight
  if mass <= 0 or weight <= 0 then
    return 1, 1, mass
  end
  local raw = weight / (weight + mass)
  return raw < minimum_factor and minimum_factor or raw, raw, mass
end

-- Only the length and base deceleration belong to the consist. The braking
-- bonus belongs to the current force and is read when evaluating a curve.
local function train_physics(train, weight)
  local brake, length = 0, 0
  local carriages = train.carriages
  for i = 1, #carriages do
    local info = carriage_info(carriages[i].name)
    brake = brake + info.brake
    length = length + info.length
  end
  return length, weight > 0 and brake / weight or 0
end

local function top_speed(train, speed)
  if speed < 0 then
    return train.max_backward_speed
  end
  return train.max_forward_speed
end

-- State ----------------------------------------------------------------------------------------
-- storage.otsr = {
--   records = { [train_id] = record }, wheel = { [tick] = { train_id, ... } },
--   scheduled = number of records with a due tick, alerts = { [train_id] = alerted entity },
-- }
-- record = { id, train, k, manual, speed, tick, streak, odo, brake, len, due,
--            curve tracking: cmode, psize, ptotal, cum, lo, si, ss, sx, sy, sc, segs, sf, walk_due,
--            known, last_s }
-- Wheel entries are not removed when a record is rescheduled or forgotten; an entry only counts
-- when the record still exists and its due tick equals the bucket tick.

local function new_state(old)
  return { records = {}, wheel = {}, scheduled = 0, alerts = old and old.alerts or {}, notices = old and old.notices or {} }
end

local ticking = false
local on_tick

local function set_ticking(enabled)
  if enabled ~= ticking then
    ticking = enabled
    script.on_event(defines.events.on_tick, enabled and on_tick or nil)
  end
end

local function sync_ticking(state)
  if state.scheduled > 0 then
    set_ticking(true)
  else
    if next(state.wheel) then state.wheel = {} end -- every remaining entry is stale
    set_ticking(false)
  end
end

local function schedule(state, record, tick)
  -- A driver, state or schedule notification can arrive before today's
  -- bucket is consumed. Never postpone an earlier live wake for a later one.
  if record.due and record.due >= game.tick and record.due <= tick then return end
  if not record.due then
    state.scheduled = state.scheduled + 1
  end
  record.due = tick
  local bucket = state.wheel[tick]
  if bucket then
    bucket[#bucket + 1] = record.id
  else
    state.wheel[tick] = { record.id }
  end
end

local function forget(state, id)
  local record = state.records[id]
  if record then
    if record.due then
      state.scheduled = state.scheduled - 1
    end
    state.records[id] = nil
  end
end

local function reset_curves(record)
  record.cmode = nil
  record.psize = nil
  record.ptotal = nil
  record.path_front, record.path_end, record.path_progress, record.edge = nil, nil, nil, nil
  record.last_s, record.occupied_due = nil, nil
  record.cum = {}
  record.lo = nil
  record.si = nil
  record.ss = nil
  record.sx = nil
  record.sy = nil
  record.sc = false
  record.segs = {}
  record.sf = 1
  record.walk_due = 0
  record.walk_end = nil
  record.walk_occupied = false
  record.known = 0
  record.ps = nil
  record.podo = nil
end

-- Alerts -----------------------------------------------------------------------------------------

local function clear_alert(state, id)
  local entity = state.alerts[id]
  if entity == nil then
    return
  end
  state.alerts[id] = nil
  local notice = state.notices and state.notices[id]
  if notice then state.notices[id] = nil end
  if entity.valid and notice then
    -- signal-alert is shared with other mods; target just the message we sent,
    -- including recipients who have changed force since departure.
    for index in pairs(notice.players) do
      local player = game.get_player(index)
      if player then
        player.remove_alert({entity = entity, type = defines.alert_type.custom, icon = ALERT_ICON, message = notice.message})
      end
    end
  end
end

local function raise_alert(state, train, raw)
  local stock = train.front_stock or train.carriages[1]
  if not stock then
    return
  end
  local message = { "otsr.alert-overloaded", string.format("%.0f", raw * 100), string.format("%.0f", minimum_factor * 100) }
  local players = {}
  for _, player in pairs(stock.force.connected_players) do
    if player.mod_settings["otsr-overload-alert"].value then
      player.add_custom_alert(stock, ALERT_ICON, message, true)
      players[player.index] = true
    end
  end
  if not next(players) then return end
  state.notices = state.notices or {}
  state.notices[train.id] = {players = players, message = message,
    registration = script.register_on_object_destroyed(train)}
  state.alerts[train.id] = stock
end

-- Tracking ---------------------------------------------------------------------------------------

-- Re-evaluates a valid train from scratch (cargo, physics, curve data) and schedules it for the
-- next tick when it should be tracked. Returns the unclamped factor of a tracked train.
local function track(state, train)
  local id = train.id
  local manual = train.manual_mode
  if not manual and WAITING[train.state] then
    forget(state, id)
    return nil
  end
  local slots, fluid, cargo_capable = measure(train, true)
  local weight = train.weight
  local k, raw = factor_for(weight, slots, fluid)
  local fluid_capable = fluid_weight > 0 and #train.fluid_wagons > 0
  if not manual and k >= 1 and not curves_on and not fluid_capable and not cargo_capable then
    forget(state, id)
    return raw
  end
  local record = state.records[id]
  if not record then
    record = { id = id, odo = 0 }
    state.records[id] = record
  end
  record.train = train
  record.k = k
  record.slots, record.fluid_capable = slots, fluid_capable
  record.cargo_capable = cargo_capable
  record.cargo_due = game.tick + CARGO_PERIOD - id % COLD_PERIOD
  record.manual = manual
  record.speed = train.speed
  record.tick = game.tick
  record.streak = 0
  record.brake = nil
  if curves_on then
    record.len, record.brake_base = train_physics(train, weight)
  else
    record.len, record.brake_base = nil, nil
  end
  reset_curves(record)
  schedule(state, record, game.tick + 1)
  return raw
end

local function rebuild()
  local old = storage.otsr
  local state = new_state(old)
  storage.otsr = state
  for id, entity in pairs(state.alerts) do
    local train = entity.valid and entity.train
    if not (train and train.valid and train.id == id) then clear_alert(state, id) end
  end
  for _, train in pairs(game.train_manager.get_trains({})) do
    track(state, train)
  end
  sync_ticking(state)
end

-- Curve look-ahead -------------------------------------------------------------------------------
-- Curves ahead are kept as a flat list of segments {s0, s1, ...} in a distance coordinate along the
-- train's way: the path coordinate (cumulative distance between rail centres from the rail where
-- scanning started) for automatic trains, the odometer for path-less trains.

-- Extends the scan of the path rails until index `min_index` and distance `target` are covered.
local function scan_path(record, rails, size, min_index, target)
  local cum, segs = record.cum, record.segs
  local i, s, x, y, inside = record.si, record.ss, record.sx, record.sy, record.sc
  while i < size and (i < min_index or s == nil or s < target) do
    local rail = rails[i + 1]
    if not (rail and rail.valid) then
      break
    end
    i = i + 1
    local position = rail.position
    local px, py = position.x, position.y
    if s == nil then
      s = 0
    else
      local dx, dy = px - x, py - y
      s = s + sqrt(dx * dx + dy * dy)
    end
    x, y = px, py
    record.edge = rail
    cum[i] = s
    local curved = CURVE_TYPES[rail.type] or false
    if curved then
      if inside then
        segs[#segs] = s
      else
        segs[#segs + 1] = s
        segs[#segs + 1] = s
      end
    end
    inside = curved
  end
  record.si, record.ss, record.sx, record.sy, record.sc = i, s, x, y, inside
  record.known = i >= size and huge or (s or 0)
end

-- Position of the front of an automatic train on its path, or nil without a usable path.
local function path_position(record, train, horizon)
  local path = train.path
  if not (path and path.valid) then
    return nil
  end
  local size, total, current = path.size, path.total_distance, path.current
  if current < 1 or current > size then
    return nil
  end
  local front, destination, travelled = path.is_front, train.path_end_rail, path.travelled_distance
  -- Reuse the one live path accessor for both the continuity check and scan.
  -- Do not keep it between callbacks, even when the path looks unchanged.
  local rails = path.rails
  -- A re-route can have the same size and length (parallel station tracks).
  -- Keep only stable entity references and scalars, never the transient LuaRailPath.
  if record.cmode ~= PATH_MODE or record.psize ~= size or record.ptotal ~= total or current < record.lo
     or record.path_front ~= front or record.path_end ~= destination
     or (record.path_progress and travelled < record.path_progress)
     or (record.edge and (not record.edge.valid or rails[record.si] ~= record.edge)) then
    reset_curves(record)
    record.cmode = PATH_MODE
    record.psize = size
    record.ptotal = total
    record.path_front, record.path_end = front, destination
    record.si = current - 1
    record.lo = current
    record.occupied_due = 0
  end
  record.path_progress = travelled
  local cum = record.cum
  for i = record.lo, current - 1 do
    cum[i] = nil
  end
  record.lo = current
  local s = cum[current]
  local last
  if s == nil then
    -- Reach the current rail first; the horizon is measured from it.
    last = #rails
    scan_path(record, rails, last < size and last or size, current, -huge)
    s = cum[current]
    if s == nil then
      reset_curves(record)
      return nil
    end
  end
  if record.known < s + horizon then
    last = last or #rails
    scan_path(record, rails, last < size and last or size, current, s + horizon)
  end
  -- The rail index moves in steps of a whole rail. The estimate advances with the odometer and is
  -- only kept between the current and the next rail centre, so the allowed speed falls smoothly.
  local estimate = s
  if record.ps then
    estimate = record.ps + (record.odo - record.podo)
    if estimate < s then
      estimate = s
    end
    local next_s = cum[current + 1]
    if next_s and estimate > next_s then
      estimate = next_s
    end
  end
  record.ps = estimate
  record.podo = record.odo
  return estimate
end

local function add_segment(list, s0, s1)
  local n = #list
  if n >= 2 and s0 <= list[n] + MARGIN then
    if s1 > list[n] then
      list[n] = s1
    end
  else
    list[n + 1] = s0
    list[n + 2] = s1
  end
end

local function occupies_curve(train)
  for _, rail in pairs(train.get_rails()) do
    if rail.valid and CURVE_TYPES[rail.type] then return true end
  end
  return false
end

-- Odometer position of a path-less train; looks along the rails every WALK_PERIOD ticks.
local function walk_position(record, train, speed, horizon, tick)
  if record.cmode ~= WALK_MODE then
    reset_curves(record)
    record.cmode = WALK_MODE
  end
  local s = record.odo
  local leading = speed < 0 and BACK or FRONT
  if record.walk_end ~= leading then
    -- The old ahead segments have no meaning from the opposite end. Hold the
    -- cap only for curves actually under the consist, not near the old front.
    record.walk_occupied = true
    record.walk_end = leading
    record.segs, record.sf, record.walk_due, record.known = {}, 1, 0, 0
  end
  if tick < record.walk_due then
    return s
  end
  record.walk_due = tick + WALK_PERIOD
  if record.walk_occupied then record.walk_occupied = occupies_curve(train) end
  -- Keep the segments the front has already entered: the rest of the train may still be on them.
  -- Segments ahead are found again; a start seen before keeps its old value, so the measured
  -- distance does not jitter with the position of the front within its rail.
  local segs, kept, ahead = record.segs, {}, {}
  for j = record.sf, #segs - 1, 2 do
    if segs[j] <= s + MARGIN then
      kept[#kept + 1] = segs[j]
      kept[#kept + 1] = segs[j + 1]
    else
      ahead[#ahead + 1] = segs[j]
    end
  end
  local function stable(s0)
    for i = 1, #ahead do
      local old = ahead[i]
      if old - s0 <= MARGIN and s0 - old <= MARGIN then
        return old
      end
    end
    return s0
  end
  local known = s
  local rail_end = train.get_rail_end(leading)
  local rail = rail_end and rail_end.rail
  if rail then
    local position = rail.position
    local x, y = position.x, position.y
    local d = 0
    local inside = CURVE_TYPES[rail.type] or false
    local start = 0
    local steps = 0
    local ended = false
    while d < horizon do
      if steps >= MAX_WALK_STEPS then
        break
      end
      if not rail_end.move_natural() then
        ended = true
        break
      end
      steps = steps + 1
      rail = rail_end.rail
      position = rail.position
      local dx, dy = position.x - x, position.y - y
      local next_d = d + sqrt(dx * dx + dy * dy)
      x, y = position.x, position.y
      local curved = CURVE_TYPES[rail.type] or false
      if curved and not inside then
        start = next_d
      elseif inside and not curved then
        add_segment(kept, stable(s + start), s + d)
      end
      inside = curved
      d = next_d
    end
    if inside then
      add_segment(kept, stable(s + start), s + d)
    end
    known = ended and huge or s + d
  end
  record.segs = kept
  record.sf = 1
  record.known = known
  return s
end

-- Returns the highest speed allowed now (tiles/tick, absolute) and the ticks the train may sleep.
local function curve_limit(record, train, speed, abs, tick)
  local vmax = top_speed(train, speed)
  if record.brake_base == nil then
    record.len, record.brake_base = train_physics(train, train.weight)
  end
  local stock = train.front_stock
  local brake = record.brake_base * (1 + (stock and stock.force.train_braking_force_bonus or 0))
  record.brake = brake
  if vmax <= 0 or brake <= 0 then
    return huge, MAX_SLEEP
  end
  local vlim = vmax * curve_share
  local decel = brake * CURVE_BRAKING
  local reach = (vmax * vmax - vlim * vlim) / (2 * decel) -- braking distance from top speed
  local s
  if not train.manual_mode then
    s = path_position(record, train, reach + 2 * MARGIN + vmax * MAX_SLEEP)
  end
  local sleep_cap = MAX_SLEEP
  if not s then
    s = walk_position(record, train, speed, reach + 2 * MARGIN + vmax * WALK_PERIOD, tick)
    sleep_cap = record.walk_due - tick
    if sleep_cap < 1 then
      sleep_cap = 1
    end
    if record.walk_occupied then record.last_s = nil; return vlim, sleep_cap end
  elseif record.occupied_due then
    -- A new path starts at the front. Until its tail clears the curve beneath
    -- the consist, looking ahead alone would release the speed cap too soon.
    if tick >= record.occupied_due then
      record.occupied_due = occupies_curve(train) and tick + WALK_PERIOD or nil
    end
    if record.occupied_due then record.last_s = nil; return vlim, record.occupied_due - tick end
  end
  record.last_s = s

  local segs, j = record.segs, record.sf
  local hold = record.len + MARGIN
  while segs[j] and segs[j + 1] + hold < s do
    j = j + 2
  end
  if j > 128 and j * 2 > #segs and not record.sc then
    local remaining = {}
    for i = j, #segs do remaining[#remaining + 1] = segs[i] end
    record.segs, segs, j = remaining, remaining, 1
  end
  record.sf = j
  local s0 = segs[j]
  if not s0 then
    local free = record.known - s - reach - MARGIN
    local sleep = free >= vmax * sleep_cap and sleep_cap or floor(free / vmax)
    return huge, sleep < 1 and 1 or sleep
  end

  local distance = s0 - MARGIN - s
  local allowed = vlim
  if distance > 0 then
    allowed = sqrt(vlim * vlim + 2 * decel * distance)
    local free = distance - reach
    if free > 0 then
      -- Even at top speed no braking is needed before the train has covered `free`.
      local sleep = free >= vmax * sleep_cap and sleep_cap or floor(free / vmax)
      return allowed, sleep < 1 and 1 or sleep
    end
  end
  local gap = allowed - abs
  if gap <= allowed * (1 - CLOSE_SHARE) then
    return allowed, 1
  end
  -- The allowed speed falls by at most `decel` per tick of approach, the train gains at most
  -- ACCEL_BOUND per tick.
  local sleep = floor(gap / (ACCEL_BOUND + decel))
  if sleep > WALK_PERIOD then
    sleep = WALK_PERIOD
  end
  if sleep > sleep_cap then
    sleep = sleep_cap
  end
  return allowed, sleep < 1 and 1 or sleep
end

-- Per-tick processing ----------------------------------------------------------------------------

local function wake(state, record, tick)
  local train = record.train
  if not train.valid then
    forget(state, record.id)
    return
  end
  local speed = train.speed
  local previous = record.speed
  local abs = speed < 0 and -speed or speed
  local previous_abs = previous < 0 and -previous or previous
  local elapsed = tick - record.tick
  if elapsed < 1 then
    elapsed = 1
  end
  record.tick = tick
  record.odo = record.odo + (abs + previous_abs) * 0.5 * elapsed

  -- Cargo inertia: scale the gain since the last check.
  local target = abs
  local gain = 0
  if speed ~= 0 and previous * speed >= 0 and abs > previous_abs then
    gain = abs - previous_abs
    if record.slots == nil or record.manual and previous == 0 or record.cargo_capable == nil
       or record.cargo_capable and tick >= (record.cargo_due or 0) then
      -- Mods can also change the cargo of a moving wagon. Sampling only on
      -- acceleration keeps coasting and parked trains off the inventory path.
      local slots, fluid, cargo_capable = measure(train, true)
      record.slots, record.cargo_capable = slots, cargo_capable
      record.cargo_due = tick + CARGO_PERIOD
      record.fluid_capable = fluid_weight > 0 and #train.fluid_wagons > 0
      record.k = factor_for(train.weight, slots, fluid)
    elseif record.fluid_capable then
      -- A moving fluid wagon can feed a turret before the next stop.
      record.k = factor_for(train.weight, record.slots, measure_fluid(train))
    end
    if record.k < 1 then
      target = previous_abs + gain * record.k
    end
  end

  local delay
  if record.k < 1 or record.manual or record.fluid_capable then
    if gain > GROWTH_EPSILON * elapsed then
      record.streak = 0
      delay = 1
    elseif record.manual and #train.passengers > 0 then
      delay = 1 -- a player at the controls may accelerate at any moment
    elseif record.streak < HOT_PATIENCE then
      record.streak = record.streak + 1
      delay = record.streak < HOT_PATIENCE and 1 or COLD_PERIOD
    else
      delay = COLD_PERIOD
    end
  end

  if not delay and record.cargo_capable then delay = MAX_SLEEP end

  -- Curves: lower the speed further if needed, never faster than full braking.
  if curves_on then
    local curve_delay
    if target > 0 then
      local allowed
      allowed, curve_delay = curve_limit(record, train, speed, target, tick)
      if target > allowed then
        local lowered = target - record.brake
        target = lowered > allowed and lowered or allowed
        curve_delay = 1
      end
    elseif not record.manual then
      curve_delay = DEPART_PERIOD
    end
    if curve_delay and (not delay or curve_delay < delay) then
      delay = curve_delay
    end
  end

  if target ~= abs then
    speed = speed < 0 and -target or target
    train.speed = speed
    -- A state change can retire or reschedule this record during the write.
    -- Never charge the same acceleration twice on the replacement wake.
    if storage.otsr ~= state or state.records[record.id] ~= record then return end
    if not train.valid then forget(state, record.id); return end
    if record.due then record.speed = train.speed; return end
  end
  record.speed = speed

  if delay then
    schedule(state, record, tick + delay)
  else
    forget(state, record.id)
  end
end

on_tick = function(event)
  local state = storage.otsr
  local tick = event.tick
  local wheel = state.wheel
  local bucket = wheel[tick]
  if bucket then
    wheel[tick] = nil
    local records = state.records
    for i = 1, #bucket do
      local record = records[bucket[i]]
      if record and record.due == tick then
        record.due = nil
        state.scheduled = state.scheduled - 1
        wake(state, record, tick)
        if storage.otsr ~= state then return end -- a settings listener rebuilt the wheel
      end
    end
  end
  -- The last due record is temporarily unscheduled during a speed write.
  -- A nested train event can have unregistered on_tick in that interval.
  if state.scheduled == 0 or not ticking then sync_ticking(state) end
end

-- Events -----------------------------------------------------------------------------------------

local function on_train_changed_state(event)
  local train = event.train
  if not (train and train.valid) then
    return
  end
  local state = storage.otsr
  local id = train.id
  local record = state.records[id]
  local old_state = event.old_state
  local was_stopped = WAITING[old_state] or MANUAL_STATE[old_state]

  if not was_stopped then
    -- Reuse the composition and slot estimates while moving; fluid is sampled
    -- when applying inertia and a changed path is detected by curve look-ahead.
    if record then
      if not train.manual_mode and WAITING[train.state] then
        forget(state, id)
      else
        record.manual = train.manual_mode
        record.streak = 0
        schedule(state, record, game.tick + 1)
      end
      sync_ticking(state)
      return
    end
    if not train.manual_mode and (WAITING[train.state] or not curves_on and fluid_weight == 0 and slot_weight == 0) then
      return
    end
  end

  -- Leaving a stop or manual control (cargo may have changed), or entering manual control.
  local raw = track(state, train)
  if not train.manual_mode and WAITING[old_state] and not WAITING[train.state] then
    clear_alert(state, id)
    if raw and raw < minimum_factor then
      raise_alert(state, train, raw)
    end
  end
  sync_ticking(state)
end

local function on_train_created(event)
  local state = storage.otsr
  local old_1, old_2 = event.old_train_id_1, event.old_train_id_2
  if old_1 then
    forget(state, old_1)
    clear_alert(state, old_1)
  end
  if old_2 then
    forget(state, old_2)
    clear_alert(state, old_2)
  end
  local train = event.train
  if train and train.valid then
    track(state, train)
  end
  sync_ticking(state)
end

local function on_player_driving_changed_state(event)
  local state = storage.otsr
  local function driver_changed(entity, previous)
    local train = entity and entity.valid and entity.train
    if not (train and train.valid and train.manual_mode) or train == previous then return end
    local record = state.records[train.id]
    if record then
      record.streak = 0
      schedule(state, record, game.tick + 1)
    else
      track(state, train)
    end
    return train
  end
  -- A replacement can retire the event vehicle before this handler runs.
  -- The new physical vehicle may already be part of a different manual train.
  local previous = driver_changed(event.entity)
  local player = game.get_player(event.player_index)
  if player then driver_changed(player.physical_vehicle, previous) end
  sync_ticking(state)
end

local function invalidate_route(event)
  local train = event.train
  local state = storage.otsr
  local record = train and train.valid and state.records[train.id]
  if curves_on and record then
    reset_curves(record)
    schedule(state, record, game.tick + 1)
    sync_ticking(state)
  end
end

local function forget_recipient(event)
  local state, index = storage.otsr, event.player_index
  if not index then return end
  local player = game.get_player(index)
  for id, notice in pairs(state.notices or {}) do
    if notice.players[index] then
      notice.players[index] = nil
      local entity = state.alerts[id]
      if player and entity and entity.valid then
        player.remove_alert({entity = entity, type = defines.alert_type.custom, icon = ALERT_ICON, message = notice.message})
      end
      if not next(notice.players) then clear_alert(state, id) end
    end
  end
end

local function on_runtime_mod_setting_changed(event)
  if event.setting and event.setting:sub(1, 5) == "otsr-" and event.setting_type == "runtime-global" then
    read_settings()
    local state = storage.otsr
    -- A departure notice quotes the old weight and clamp. Do not retain it
    -- after changing the load model or create a synthetic departure.
    if event.setting ~= "otsr-curve-speed" then
      for id in pairs(state.alerts) do clear_alert(state, id) end
    end
    rebuild()
  elseif event.setting == "otsr-overload-alert" and event.player_index then
    local player = game.get_player(event.player_index)
    if player and not player.mod_settings[event.setting].value then forget_recipient(event) end
  end
end

-- Inspection -------------------------------------------------------------------------------------

local function describe(train)
  -- Callable from other mods at any time, also from their on_init on load, which runs before this
  -- mod's on_load / on_configuration_changed: settings may be unread and storage of an old version.
  if not slot_weight then
    read_settings()
  end
  local slots, fluid = measure(train)
  local weight = train.weight
  local k, raw, mass = factor_for(weight, slots, fluid)
  local state = storage.otsr
  local record = state and state.records and state.records[train.id]
  local curve_limit_kmh
  if curves_on then
    local speed = train.speed
    if speed == 0 then
      local path = train.path
      if path and path.valid then
        speed = path.is_front and 1 or -1
      elseif train.max_forward_speed <= 0 then
        speed = -1
      end
    end
    curve_limit_kmh = top_speed(train, speed) * curve_share * KMH
  end
  local next_curve
  if record and record.segs and record.sf and record.last_s then
    local s0 = record.segs[record.sf]
    if s0 then
      next_curve = s0 - record.last_s
    end
  end
  return {
    train_id = train.id,
    weight = weight,
    slots = slots,
    fluid = fluid,
    mass = mass,
    factor = k,
    raw_factor = raw,
    overloaded = raw < minimum_factor,
    tracked_factor = record and type(record.k) == "number" and record.k or nil,
    curve_limit_kmh = curve_limit_kmh,
    next_curve = next_curve,
    next_check = record and record.due or nil,
    status = record and "tracked" or "idle",
  }
end

remote.add_interface("OverloadedTrainsSimple-reforged", {
  -- Returns the current load estimate, curve limit and tracking status of a train, or nil.
  describe_train = function(train_id)
    local train = game.train_manager.get_train_by_id(train_id)
    if train and train.valid then
      return describe(train)
    end
  end,
})

local function curve_text(info)
  if info.curve_limit_kmh then
    return { "otsr.curve-limit", string.format("%.0f", info.curve_limit_kmh) }
  end
  return { "otsr.curve-off" }
end

commands.add_command("otsr", { "otsr.command-help" }, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then
    return
  end
  local entity = player.selected
  local train = entity and entity.valid and entity.train
  if not train then
    entity = player.physical_vehicle
    train = entity and entity.valid and entity.train
  end
  if not (train and train.valid) then
    player.print({ "otsr.no-train" })
    return
  end
  local info = describe(train)
  player.print({
    "otsr.info",
    info.train_id,
    string.format("%.0f", info.weight),
    string.format("%.1f", info.slots),
    string.format("%.0f", info.fluid),
    string.format("%.0f", info.mass),
    string.format("%.3f", info.factor),
    { "otsr.status-" .. info.status },
  })
  player.print(curve_text(info))
end)

panel.install(describe, curve_text, forget_recipient)

-- Lifecycle --------------------------------------------------------------------------------------

script.on_init(function()
  read_settings()
  rebuild()
  panel.rebuild()
end)

script.on_load(function()
  read_settings()
  panel.on_load()
  local state = storage.otsr
  if state and state.scheduled and state.scheduled > 0 then
    set_ticking(true)
  end
end)

script.on_configuration_changed(function()
  read_settings()
  rebuild()
  panel.rebuild()
end)

script.on_event(defines.events.on_train_changed_state, on_train_changed_state)
script.on_event(defines.events.on_train_created, on_train_created)
script.on_event(defines.events.on_player_driving_changed_state, on_player_driving_changed_state)
script.on_event(defines.events.on_runtime_mod_setting_changed, on_runtime_mod_setting_changed)
script.on_event(defines.events.on_train_schedule_changed, invalidate_route)
script.on_event(defines.events.on_object_destroyed, function(event)
  local state, id = storage.otsr, event.useful_id
  if event.type ~= defines.target_type.train or not state or not state.alerts[id] then return end
  local notice = state.notices and state.notices[id]
  if not (notice and notice.registration) or notice.registration == event.registration_number then
    clear_alert(state, id)
  end
end)
script.on_event(defines.events.on_pre_player_removed, forget_recipient)
