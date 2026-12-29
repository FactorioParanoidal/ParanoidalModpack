-- Physics state is keyed by vehicle, not by player: a passenger leaving must
-- neither stop the driver nor postpone an existing one-tick start.
local vehicles = require("vehicles")
local M = {}
local abs, floor, min, max = math.abs, math.floor, math.min, math.max
local sin, sqrt, atan2, tau, random = math.sin, math.sqrt, math.atan2, 2 * math.pi, math.random
local braking = defines.riding.acceleration.braking
local straight = defines.riding.direction.straight
local flying, dusty, hard, hard_names = {}, {}, {}, nil

local function flycar(name)
  if flying[name] == nil then
    local mask = prototypes.entity[name].collision_mask
    flying[name] = not (mask and mask.layers and mask.layers.player)
  end
  return flying[name]
end

local function hard_tiles()
  if not hard_names then
    hard_names = {}
    for name, tile in pairs(prototypes.tile) do
      if tile.vehicle_friction_modifier <= 0.9 then
        hard[name] = true
        hard_names[#hard_names + 1] = name
      end
    end
  end
  return hard_names
end

local function dusty_tile(name)
  if dusty[name] == nil then
    dusty[name] = (name:find("sand", 1, true) or name:find("desert", 1, true) or name:find("dirt", 1, true)) ~= nil
  end
  return dusty[name]
end

local function vector(o, length)
  return sin(o * tau) * length, sin((o + 0.75) * tau) * length
end

local function heading(x, y) return 0.5 - atan2(x, y) / tau end
local function wrap(d)
  if d < -0.5 then return d + 1 elseif d > 0.5 then return d - 1 end
  return d
end

local function forget(unit)
  storage.cars[unit], storage.tanks[unit], storage.pending[unit], storage.sound_tick[unit] = nil, nil, nil, nil
end

local function driven(e)
  return e and e.valid and e.type == "car" and e.get_driver()
end

function M.track(e, tick)
  if not (e and e.valid and e.type == "car" and vehicles.tracked(e.name)) then return end
  local unit = e.unit_number
  if not e.get_driver() then
    forget(unit)
  elseif vehicles.tank(e.name) then
    storage.tanks[unit] = e
  elseif not storage.cars[unit] and not storage.pending[unit] then
    storage.pending[unit] = {entity = e, tick = tick + 1}
  end
end

local function start(e)
  local position, speed, o = e.position, e.speed, e.orientation
  local dx, dy = vector(o, speed)
  storage.cars[e.unit_number] = {
    entity = e, drift = {x = dx, y = dy}, position = position, last_pos = position,
    idle_ticks = 0, orientation = o, last_speed = speed, surface_index = e.surface.index,
  }
end

function M.moved(e)
  if not (e and e.valid and e.type == "car") then return end
  local unit = e.unit_number
  if not storage.cars[unit] then return end
  if e.get_driver() then start(e) else forget(unit) end
end

function M.rebuild()
  for unit, car in pairs(storage.cars) do
    local e = car.entity
    if not driven(e) or not vehicles.tracked(e.name) then
      forget(unit)
    elseif vehicles.tank(e.name) then
      forget(unit)
      storage.tanks[unit] = e
    elseif not car.position or not car.drift or car.surface_index ~= e.surface.index then
      start(e)
    end
  end
  for unit, e in pairs(storage.tanks) do
    if not driven(e) or not vehicles.tracked(e.name) then
      forget(unit)
    elseif not vehicles.tank(e.name) then
      forget(unit)
      M.track(e, game.tick)
    end
  end
  for unit, entry in pairs(storage.pending) do
    local e = entry.entity
    if not driven(e) or not vehicles.tracked(e.name) or storage.cars[unit] or storage.tanks[unit] then
      storage.pending[unit] = nil
    end
  end
  for unit in pairs(storage.sound_tick) do
    if not storage.cars[unit] then storage.sound_tick[unit] = nil end
  end
end

local function mark(surface, x, y, speed, unit, tick)
  if not hard[surface.get_tile(x, y).name] then return end
  local pos = {x, y}
  surface.create_entity{name = "drifting-tire-marks", position = pos}
  if (storage.sound_tick[unit] or 0) + 12 < tick then
    storage.sound_tick[unit] = tick
    surface.play_sound{path = "vehphy-squeel-" .. random(3), position = pos,
      volume_modifier = max(0.4, min(0.8, abs(speed) ^ 0.4 * 1.2)) * 0.7}
  end
end

local function tire_marks(surface, pos, last, o, speed, unit, tick)
  local dx, dy = pos.x - last.x, pos.y - last.y
  local d2 = dx * dx + dy * dy
  if d2 <= 0.05 * 0.05 then return end
  local lx, ly = vector(o + 0.4, 1.2)
  local rx, ry = vector(o + 0.6, 1.2)
  local count = d2 > 0.35 * 0.35 and 3 or (d2 > 0.2 * 0.2 and 2 or 1)
  for i = 1, count do
    local x, y = last.x + dx * i / count + 0.05, last.y + dy * i / count + 0.1
    mark(surface, x + lx, y + ly, speed, unit, tick)
    mark(surface, x + rx, y + ry, speed, unit, tick)
  end
end

local function tanks(tick)
  for unit, e in pairs(storage.tanks) do
    if not driven(e) then
      forget(unit)
    else
      local speed = abs(e.speed)
      if (speed > 0.08 and tick % max(1, min(10, floor(2 / speed))) == 0)
        or (speed < 0.08 and tick % 5 == 1 and e.riding_state.direction ~= straight) then
        local pos, surface = e.position, e.surface
        if dusty_tile(surface.get_tile(pos.x, pos.y).name) then
          surface.create_trivial_smoke{name = "hover-smoke", position = {pos.x, pos.y + 0.04}}
        end
      end
    end
  end
end

local function car_step(unit, car, tick)
  local e = car.entity
  local speed, pos = e.speed, e.position
  local drift = car.drift
  if speed == 0 and car.last_speed == 0 and car.idle_ticks >= 49 then
    car.last_pos, car.position = pos, pos
    -- An idle turn or an unannounced transfer is not steering input on restart.
    car.orientation, car.surface_index = e.orientation, e.surface_index
    drift.x, drift.y = 0, 0
    return
  end
  local surface, original = e.surface, speed
  local mx, my = pos.x - car.position.x, pos.y - car.position.y
  -- A scripted transfer may omit script_raised_teleported. Never interpolate
  -- back across a map, or interpret a change of surface as a collision.
  local reach = max(2, 2 * abs(speed), 2 * abs(car.last_speed))
  local surface_index = surface.index
  if (car.surface_index and car.surface_index ~= surface_index) or mx * mx + my * my > reach * reach then
    start(e)
    return
  end
  car.surface_index = surface_index
  local airborne = flycar(e.name)
  if speed == 0 and car.last_speed ~= 0 and not airborne then
    if car.last_pos and e.teleport(car.last_pos) then pos = e.position end
    car.last_pos, car.position = pos, pos
    drift.x, drift.y, mx, my = 0, 0, 0, 0
  end
  car.idle_ticks = speed == 0 and car.idle_ticks + 1 or 0
  local brake, o = e.riding_state.acceleration == braking, e.orientation
  local mult = airborne and (brake and 0.97 or 0.95) or (brake and 0.95 or 0.865)
  local paved, aligned = false, false
  if not airborne and speed ~= 0 then
    local names = hard_tiles()
    paved = #names > 0 and surface.count_tiles_filtered{position = pos, radius = 1.5, name = names, limit = 1} > 0
    if paved then
      mult = 0.6 + max(0, 0.7 - abs(speed)) * 0.5
      if brake then
        local motion = speed < 0 and (o + 0.5) % 1 or o
        aligned = abs(wrap(heading(drift.x, drift.y) - motion)) < 0.029
        if aligned then
          if speed > 0 then speed = max(0, speed - 0.004) end
        else
          mult = mult + abs(speed) * 0.45
        end
      end
      mult = min(0.95, mult)
    end
  end
  local dx = mx * (1 - mult) + drift.x * mult
  local dy = my * (1 - mult) + drift.y * mult
  local turn = wrap(o - car.orientation)
  if not brake then
    local handling = max(0.4, 1.1 - abs(speed) / (airborne and 3 or 1.5))
    o = (o - turn * (1 - handling)) % 1
    e.orientation = o
  elseif not airborne then
    o = (o + turn * (0.3 - abs(speed) / 1.5) / (paved and 4 or 6)) % 1
    e.orientation = o
    if paved then
      if not aligned then tire_marks(surface, pos, car.last_pos, o, speed, unit, tick) end
    elseif speed ~= 0 and (storage.sound_tick[unit] or 0) + 12 < tick then
      storage.sound_tick[unit] = tick
      surface.play_sound{path = "vehphy-dirt", position = pos,
        volume_modifier = max(0.2, min(0.8, abs(speed) ^ 0.4 * 1.2)) * 0.75}
    end
  end
  car.orientation, car.last_pos = o, pos
  if dx * dx + dy * dy > 0.000001 then
    local target = {x = car.position.x + dx, y = car.position.y + dy}
    if not e.teleport(target) then
      drift.x, drift.y = 0, 0
      car.position, car.last_speed = pos, e.speed
      return
    end
    local sx, sy = pos.x - target.x, pos.y - target.y
    local slide = sqrt(sx * sx + sy * sy) * 0.01
    speed = speed > 0 and max(0, speed - slide) or min(0, speed + slide)
    if not airborne and tick % 4 == 2 and not paved then
      surface.create_trivial_smoke{name = "hover-smoke", position = pos}
    end
    drift.x, drift.y = dx, dy
    car.position = e.position
  else
    drift.x, drift.y = mx * 0.9 + dx * 0.1, my * 0.9 + dy * 0.1
    car.position = pos
  end
  -- The original drift slowdown is forward-only. Braking must never send a
  -- stationary car backwards or accelerate a reversing car.
  if original > 0 then
    local skew = abs(wrap(heading(dx, dy) - o))
    speed = speed * (1 - max(0, skew - 0.1) / 5)
    if speed < original - 0.003 then e.speed = speed + 0.003 end
  end
  car.last_speed = e.speed
end

function M.tick(tick)
  if next(storage.tanks) then tanks(tick) end
  for unit, car in pairs(storage.cars) do
    if driven(car.entity) then car_step(unit, car, tick) else forget(unit) end
  end
  for unit, entry in pairs(storage.pending) do
    if tick >= entry.tick then
      storage.pending[unit] = nil
      local e = entry.entity
      if driven(e) and vehicles.tracked(e.name) and not storage.cars[unit] then
        if vehicles.tank(e.name) then storage.tanks[unit] = e else start(e) end
      end
    end
  end
end
return M
