-- VehicleSnap (Zaflis), vehicle_physics and Shield-FX (OwnlyMe). Maintain
-- their execution order and the existing per-player/per-unit save tables.
local snap = require("scripts.snap")
local drift = require("scripts.drift")
local shields = require("scripts.shields")
local E = defines.events
local ticking, on_tick = false, nil

local function active_vehicles()
  return next(storage.cars) or next(storage.tanks) or next(storage.pending)
end

local function refresh_tick()
  local needed = (active_vehicles() or next(storage.snapping) or next(storage.shields)) ~= nil
  if needed ~= ticking then
    ticking = needed
    script.on_event(E.on_tick, needed and on_tick or nil)
  end
end

on_tick = function(event)
  local tick = event.tick
  if tick % 2 == 0 and next(storage.snapping) then snap.tick() end
  if active_vehicles() then drift.tick(tick) end
  if next(storage.shields) then shields.tick(tick) end
  refresh_tick()
end

local function rebuild()
  storage.cars = storage.cars or {}
  storage.tanks = storage.tanks or {}
  storage.pending = storage.pending or {}
  storage.sound_tick = storage.sound_tick or {}
  storage.snap = storage.snap or {}
  storage.snapping = {}
  storage.shields = storage.shields or {}
  storage.version = 1
  shields.apply_settings()
  drift.rebuild()
  for index in pairs(storage.snap) do
    if not game.get_player(index) then storage.snap[index] = nil end
  end
  for _, player in pairs(game.players) do
    snap.setup(player)
    drift.track(player.physical_vehicle or player.vehicle, game.tick)
  end
  refresh_tick()
end

script.on_init(rebuild)
script.on_configuration_changed(rebuild)
script.on_load(function()
  shields.read_settings()
  refresh_tick()
end)

local function recheck(event)
  local player = game.get_player(event.player_index)
  if event.name == E.on_player_driving_changed_state then
    local car = event.entity
    drift.track(car, event.tick)
    -- The passenger can become the driver when the previous driver exits.
    if car and car.valid and car.type == "car" then
      local driver = car.get_driver()
      local current = driver and (driver.is_player() and driver or driver.player)
      if current and current.valid and current ~= player and not storage.snapping[current.index] then snap.recheck(current) end
    end
  end
  if player then
    snap.recheck(player)
    local vehicle = player.physical_vehicle or player.vehicle
    if vehicle and vehicle ~= event.entity then drift.track(vehicle, event.tick) end
  end
  refresh_tick()
end
script.on_event({E.on_player_driving_changed_state, E.on_player_changed_surface, E.on_player_died,
  E.on_player_joined_game, E.on_player_controller_changed}, recheck)
script.on_event(E.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if player then snap.setup(player); refresh_tick() end
end)
script.on_event({E.on_player_left_game, E.on_player_removed}, function(event)
  local index = event.player_index
  if event.name == E.on_player_removed then storage.snap[index] = nil end
  storage.snapping[index] = nil
  refresh_tick()
end)
script.on_event(E.script_raised_teleported, function(event)
  drift.moved(event.entity)
  refresh_tick()
end, {{filter = "type", type = "car"}})

script.on_event(E.on_runtime_mod_setting_changed, function(event)
  if event.setting == snap.setting then
    local player = event.player_index and game.get_player(event.player_index)
    if player then snap.setup(player)
    elseif not event.player_index then for _, p in pairs(game.players) do snap.setup(p) end end
    refresh_tick()
  elseif event.setting == shields.setting then
    shields.apply_settings()
    refresh_tick()
  end
end)

local function toggle(event)
  local player = game.get_player(event.player_index)
  if player then snap.toggle(player); refresh_tick() end
end
script.on_event(snap.input, toggle)
script.on_event(E.on_lua_shortcut, function(event)
  if event.prototype_name == snap.shortcut then toggle(event) end
end)

-- 'and' binds tighter than 'or' in Factorio event filters. Repeat the damage
-- predicate for each owner type so ordinary vehicle damage stays in the engine.
local damage_filters = {}
for _, kind in ipairs({"car", "spider-vehicle", "character"}) do
  damage_filters[#damage_filters + 1] = {filter = "type", type = kind}
  damage_filters[#damage_filters + 1] = {filter = "final-damage-amount", comparison = "<=", value = 0, mode = "and"}
end
script.on_event(E.on_entity_damaged, function(event)
  if shields.hit(event) and not ticking then refresh_tick() end
end, damage_filters)
