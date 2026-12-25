local M = {}
M.setting = "VehicleSnap_amount"
M.shortcut = "VehicleSnap-shortcut"
M.input = "VehicleSnap-toggle"
local abs, floor = math.abs, math.floor
local rail = 0.07405
local axes = {rail, 0.25 - rail, 0.25 + rail, 0.5 - rail, 0.5 + rail, 0.75 - rail, 0.75 + rail, 1 - rail}

local function data_for(player)
  local index = player.index
  local data = storage.snap[index]
  if not data then
    data = {enabled = true, amount = player.mod_settings[M.setting].value, ticks = 0, last = 0}
    storage.snap[index] = data
  end
  return data
end

local function delta(target, orientation)
  local d = target - orientation
  if d < -0.5 then return d + 1 elseif d > 0.5 then return d - 1 end
  return d
end

local function correction(o, amount)
  local divisions = amount == 16 and 8 or amount
  local best = delta(floor(o * divisions + 0.5) / divisions, o)
  if amount == 16 then
    for i = 1, #axes do
      local d = delta(axes[i], o)
      if abs(d) < abs(best) then best = d end
    end
  end
  return best
end

local function driven_car(player, data)
  if not (player and player.connected and data and data.enabled) then return end
  local vehicle = player.physical_vehicle or player.vehicle
  if not (vehicle and vehicle.valid and vehicle.type == "car") then return end
  local driver = vehicle.get_driver()
  if driver and (driver == player or driver == player.character) then return vehicle end
end

function M.recheck(player)
  local data = data_for(player)
  local vehicle = driven_car(player, data)
  data.ticks, data.unit = 0, nil
  if vehicle then
    storage.snapping[player.index] = true
    data.unit, data.last = vehicle.unit_number, vehicle.orientation
  else
    storage.snapping[player.index] = nil
  end
end

function M.setup(player)
  local data = data_for(player)
  data.amount = player.mod_settings[M.setting].value
  player.set_shortcut_toggled(M.shortcut, data.enabled)
  M.recheck(player)
end

function M.toggle(player)
  local data = data_for(player)
  data.enabled = not data.enabled
  player.set_shortcut_toggled(M.shortcut, data.enabled)
  player.create_local_flying_text{
    text = data.enabled and {"description.VehicleSnap_enable"} or {"description.VehicleSnap_disable"},
    position = player.position,
  }
  M.recheck(player)
end

function M.tick()
  for index in pairs(storage.snapping) do
    local player, data = game.get_player(index), storage.snap[index]
    local vehicle = driven_car(player, data)
    if not vehicle then
      -- Remote view and the return to a character both raise controller events.
      -- Destruction, on the other hand, may not raise a driving-state event.
      storage.snapping[index] = nil
    else
      if abs(vehicle.speed) <= 0.03 then
        data.ticks = 0
      else
        local o = vehicle.orientation
        if data.unit ~= vehicle.unit_number or abs(delta(o, data.last)) >= 0.001 then
          data.ticks, data.unit = 0, vehicle.unit_number
        elseif data.ticks > 1 then
          o = (o + correction(o, data.amount) * 0.2) % 1
          vehicle.orientation = o
        else
          data.ticks = data.ticks + 1
        end
        data.last = o
      end
    end
  end
end
return M
