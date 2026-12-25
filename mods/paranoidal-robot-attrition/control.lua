local shared = require("shared")
local hooks = require("scripts.hooks")
local attrition = require("scripts.attrition")
local crash = require("scripts.crash")
local panel = require("scripts.panel")
local reliability = require("scripts.reliability")
local selection = require("scripts.select")
local stats = require("scripts.stats")

-- Built-in features use the same extension points as other features would.
hooks.select = selection.pick
hooks.spare[#hooks.spare + 1] = reliability.spare

-- Raised for every crashing robot before it dies: {robot, force, surface_index, busy, wreck, detonated, ignited}.
local on_robot_crashed = script.generate_event_name()
crash.event_id = on_robot_crashed

local function init_storage()
  storage.risk = storage.risk or {}                             -- [force index][surface index] = risk
  storage.crashes = storage.crashes or {}                       -- [force index] = crashed robots
  storage.recent = storage.recent or {}                         -- [force index][minute slot] = {minute, crashes}
  storage.alerts = storage.alerts or {}                         -- [force index][surface index] = tick of the last alert
  storage.surface_multiplier = storage.surface_multiplier or {} -- [surface index] = multiplier (remote)
  storage.panels = storage.panels or {}                         -- [player index] = {entity, frame, body}
  storage.force_enabled = storage.force_enabled or {}           -- [force index] = true/false (remote)
  storage.cargo_alerts = storage.cargo_alerts or {}
  storage.scan_enabled = settings.global[shared.setting].value > 0
end

-- Drops data of forces, surfaces and players that no longer exist.
local function prune()
  for _, by_force in pairs({storage.risk, storage.crashes, storage.recent, storage.alerts, storage.force_enabled, storage.cargo_alerts}) do
    for force_index in pairs(by_force) do
      if not game.forces[force_index] then by_force[force_index] = nil end
    end
  end
  for surface_index in pairs(storage.surface_multiplier) do
    if not game.surfaces[surface_index] then storage.surface_multiplier[surface_index] = nil end
  end
  for _, by_force in pairs({storage.risk, storage.alerts, storage.cargo_alerts}) do
    for _, by_surface in pairs(by_force) do
      for surface_index in pairs(by_surface) do
        if not game.surfaces[surface_index] then by_surface[surface_index] = nil end
      end
    end
  end
  for player_index in pairs(storage.panels) do panel.close(player_index) end
end

local update_subscription
local function interval()
  if storage.scan_enabled ~= false then attrition.scan() end
  if next(storage.panels) then
    panel.refresh_all()
    if not next(storage.panels) then update_subscription() end
  end
end

local listening = false
update_subscription = function()
  -- Old saves have no scan_enabled until the next writable setup event.
  local needed = storage.scan_enabled ~= false or (storage.panels and next(storage.panels) ~= nil) or false
  if needed == listening then return end
  script.on_nth_tick(shared.interval, needed and interval or nil)
  listening = needed
end

script.on_init(function()
  init_storage()
  update_subscription()
end)
script.on_load(update_subscription)
script.on_configuration_changed(function()
  init_storage()
  prune()
  update_subscription()
end)

script.on_event(defines.events.on_gui_opened, function(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if event.entity and event.entity.valid and event.entity.type == "roboport" then
    panel.open(player, event.entity)
  elseif storage.panels[event.player_index] then
    panel.close(event.player_index)
  else
    return
  end
  update_subscription()
end)

local function close_panel(event)
  if not storage.panels[event.player_index] then return end
  panel.close(event.player_index)
  update_subscription()
end
script.on_event({defines.events.on_gui_closed, defines.events.on_player_left_game}, close_panel)
script.on_event(defines.events.on_player_removed, function(event)
  storage.panels[event.player_index] = nil
  update_subscription()
end)

local function reopen(index)
  local player = game.get_player(index)
  if player and player.opened_gui_type == defines.gui_type.entity and player.opened then
    panel.open(player, player.opened)
  elseif storage.panels[index] then
    panel.close(index)
  end
  update_subscription()
end
script.on_event(defines.events.on_player_joined_game, function(event) reopen(event.player_index) end)
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if event.setting == shared.setting_panel then
    if event.player_index then reopen(event.player_index)
    else for _, player in pairs(game.connected_players) do reopen(player.index) end end
  elseif event.setting == shared.setting then
    storage.scan_enabled = settings.global[shared.setting].value > 0
    update_subscription()
    if next(storage.panels) then panel.refresh_all() end
  end
end)

script.on_event(defines.events.on_surface_deleted, function(event)
  local index = event.surface_index
  storage.surface_multiplier[index] = nil
  for _, by_force in pairs({storage.risk, storage.alerts, storage.cargo_alerts}) do
    for _, by_surface in pairs(by_force) do by_surface[index] = nil end
  end
end)

script.on_event(defines.events.on_forces_merged, function(event)
  local source, destination = event.source_index, event.destination.index
  stats.merge(source, destination)
  for _, by_force in pairs({storage.risk, storage.alerts, storage.force_enabled, storage.cargo_alerts}) do
    by_force[source] = nil
  end
end)

local function surface_index(surface)
  local s = game.get_surface(surface)
  if not s then error("неизвестная поверхность: " .. tostring(surface)) end
  return s.index
end

remote.add_interface("paranoidal-robot-attrition", {
  -- {on_robot_crashed = id} for script.on_event.
  get_event_ids = function() return {on_robot_crashed = on_robot_crashed} end,
  -- Robots of a force crashed since the mod was added (force name or index).
  get_crash_count = function(force)
    local f = game.forces[force]
    return f and stats.total(f.index) or 0
  end,
  -- {total, last_hour} crashed robots of a force (force name or index).
  get_force_summary = function(force)
    local f = game.forces[force]
    if not f then return nil end
    return {total = stats.total(f.index), last_hour = stats.last_hour(f.index)}
  end,
  -- Crash rate multiplier of a surface (name or index) on top of the map setting; nil resets it to 1, 0 disables.
  set_surface_multiplier = function(surface, multiplier)
    if multiplier ~= nil and (type(multiplier) ~= "number" or not (multiplier >= 0 and multiplier < math.huge)) then
      error("множитель должен быть числом >= 0 или nil")
    end
    storage.surface_multiplier[surface_index(surface)] = multiplier
  end,
  -- Whether a force (name or index) is checked: true always, false never, nil back to the default (forces with
  -- players).
  set_force_enabled = function(force, enabled)
    local f = game.forces[force]
    if not f then error("неизвестная фракция: " .. tostring(force)) end
    if enabled ~= nil and type(enabled) ~= "boolean" then error("enabled должно быть логическим значением или nil") end
    storage.force_enabled[f.index] = enabled
  end,
  get_surface_multiplier = function(surface)
    return storage.surface_multiplier[surface_index(surface)] or 1
  end,
})
