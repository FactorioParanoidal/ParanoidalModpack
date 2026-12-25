-- Paranoidal Rain: weather, rain, thunder and lightning (fork of Dynamic Rain 1.2.0 by valertron with parts of
-- Real Rain 1.2.15 by Squishy1870; see README.md). Modules (scripts/):
--   config     settings snapshot (storage.cfg)        surfaces  rain surfaces (setting prain-allowed-surfaces)
--   players    players by surface, per-player hiding   weather   dry/wet phases and storm stages
--   visual     drops, splashes, puddles, wind          sound     rain loop speakers
--   thunder    thunder events, flashes, thunder sound  lightning strikes and their effects ([2.0] scripted)
--   fire       rain slowly puts fires out              combat    fire/acid damage weakened in the rain
--   solar      solar power in the rain                 pollution rain washes pollution out
--   chunks     chunk counts for the thunder rate       jobs      delayed jobs by tick
--   dark       darker sky in the rain, screen flashes  enemies   enemies bolder in the rain (damage, attacks)
--   rods       lightning attractors of other mods      forecast  weather forecast of the radar network
-- All game state lives in storage.
local R = require("scripts.registry")
local events = require("scripts.events")
require("scripts.config")
require("scripts.jobs")
require("scripts.surfaces")
require("scripts.players")
require("scripts.weather")
require("scripts.visual")
require("scripts.sound")
require("scripts.thunder")
require("scripts.lightning")
require("scripts.fire")
require("scripts.combat")
require("scripts.solar")
require("scripts.pollution")
require("scripts.chunks")
require("scripts.dark")
require("scripts.enemies")
require("scripts.rods")
require("scripts.forecast")
local commands_module = require("scripts.commands")

local function prune_weather_jobs()
  R.jobs.purge(nil, function(job)
    local index = job.surface_index
    if not index or job.kind == "radar-end" or job.kind == "brownout-end" then return false end
    if not storage.cfg.enabled or not R.surfaces.is_rain(index) then return true end
    if job.kind == "chain" then return not storage.cfg.chain end
    return not R.weather.is_raining(index) or not R.fire.can_quench(index)
  end)
end

local function retire_weather(index)
  R.weather.forget(index)
  R.fire.forget(index)
  R.thunder.forget(index)
  R.sound.stop(index)
  R.visual.forget_surface(index)
  R.forecast.forget_surface(index)
end

-- A rename can revoke rain without destroying the surface. Return the solar
-- baseline and stop local effects, but keep the timers releasing radars and loads.
local function reconcile_surfaces()
  R.surfaces.rebuild()
  R.weather.ensure()
  R.solar.reconcile()
  for index in pairs(storage.weather) do
    if not R.surfaces.is_rain(index) then retire_weather(index) end
  end
  R.pollution.reconcile()
  R.chunks.reconcile()
  R.sound.reconcile()
  prune_weather_jobs()
  R.thunder.clear_sounds()
  for _, index in ipairs(R.surfaces.rain_indices()) do
    R.fire.reconcile(index)
    if storage.cfg.enabled and R.weather.is_raining(index) then
      R.solar.sync(index, R.surfaces.get(index), true)
    end
  end
  R.combat.sync()
  R.enemies.sync()
  if storage.cfg.enabled then
    R.dark.cleanup()
  else
    R.dark.clear_all()
    R.forecast.reset_clock()
  end
end

local function reconcile()
  R.players.invalidate()
  R.cfg.load()
  storage.rods = nil -- attractors are now looked up around the strike
  reconcile_surfaces()
end

-- Called by the weather model on every phase change.
function R.on_phase(index)
  local surface = R.surfaces.get(index)
  if not surface then return end
  R.fire.reconcile(index)
  R.solar.sync(index, surface, storage.cfg.enabled and R.weather.is_raining(index))
  R.combat.sync()
  R.enemies.sync()
end

local E = defines.events

script.on_init(function()
  reconcile()
  R.players.refresh_all_hide()
  R.forecast.reconcile()
end)

script.on_configuration_changed(function()
  reconcile()
  R.players.refresh_all_hide()
  R.sound.queue_all()
  R.forecast.reconcile()
  R.lightning.reconcile_cooldowns()
end)

script.on_load(R.combat.on_load)

script.on_event(E.on_runtime_mod_setting_changed, function(event)
  local name = event.setting
  if string.sub(name, 1, #R.cfg.PREFIX) ~= R.cfg.PREFIX then return end
  if event.setting_type == "runtime-per-user" then
    local index = event.player_index
    if index then
      R.players.refresh_hide(index)
      if storage.no_flash and storage.no_flash[index] then R.dark.stop_flash(index) end
    else
      R.players.refresh_all_hide()
      for id in pairs(storage.no_flash) do R.dark.stop_flash(id) end
    end
    return
  end
  reconcile()
end)

local function on_tick(event)
  local tick = event.tick
  R.jobs.run(tick)
  if storage.flashes then R.dark.process_flashes(tick) end
  local c = storage.cfg
  if not c.enabled then return end
  local dark_tick = tick % R.dark.UPDATE == 0
  if dark_tick then R.dark.cleanup() end
  R.thunder.process_sounds(tick)
  R.weather.on_tick()
  R.sound.process_restarts()

  local weather = storage.weather
  local indices = R.surfaces.rain_indices()
  for i = 1, #indices do
    local index = indices[i]
    local surface = R.surfaces.get(index)
    local w = weather[index]
    if surface and w then
      if w.phase == "wet" then R.pollution.on_tick(index, surface) end
      if surface.valid and weather[index] == w and (w.phase == "wet" or R.weather.rain_soon(index)) then
        R.thunder.update(index, surface, R.players.on_surface(index))
      end
      -- Pollution and lightning publish synchronous events. Reacquire listeners after them.
      if surface.valid and weather[index] == w then
        local players = R.players.on_surface(index)
        local strength = #players > 0 and R.weather.ramp(index) or 0
        if dark_tick and #players > 0 then
          R.dark.update(index, players, w.phase == "wet" and R.dark_level(R.weather.stage(index)) * strength or 0)
        end
        local volume = strength > 0 and c.rain_volume * math.sqrt(strength) * math.min(1, R.weather.stage_data(index).sound) or 0
        R.sound.sync(index, surface, players, volume)
        if strength > 0 then
          R.visual.rain(index, surface, players, strength)
        elseif #players > 0 and c.post_rain and (w.post_left or 0) > 0 then
          R.visual.post_rain(index, surface, players, R.weather.post_factor(index))
        end
      end
    end
  end
end
script.on_event(E.on_tick, on_tick)

local function player_changed(event)
  R.players.invalidate()
  local player = game.get_player(event.player_index)
  if player and storage.cfg.enabled and R.surfaces.is_rain(player.surface_index) then
    R.sound.queue(player.surface_index)
  end
end
script.on_event({ E.on_player_created, E.on_player_joined_game }, function(event)
  R.players.refresh_hide(event.player_index)
  player_changed(event)
end)
local function forget_view(event)
  local index = event.player_index
  R.players.invalidate()
  R.dark.forget_player(index)
  R.thunder.forget_player(index)
  R.visual.forget_player(index)
end
script.on_event(E.on_player_changed_surface, function(event)
  forget_view(event)
  player_changed(event)
end)
script.on_event(E.on_player_changed_force, player_changed)
script.on_event(E.on_player_left_game, forget_view)
script.on_event(E.on_player_removed, function(event)
  forget_view(event)
  if storage.hide then storage.hide[event.player_index] = nil end
  if storage.no_flash then storage.no_flash[event.player_index] = nil end
end)
script.on_event(E.on_forces_merged, function()
  R.players.invalidate()
  R.sound.queue_all()
  R.forecast.reconcile()
end)
-- the rain note is not saved: restart the speakers when a game is loaded
script.on_event(E.on_singleplayer_init, function() R.sound.queue_all() end)
script.on_event(E.on_multiplayer_init, function() R.sound.queue_all() end)

local function surface_added(event)
  R.surfaces.rebuild()
  if not R.surfaces.is_rain(event.surface_index) then return end
  R.weather.ensure()
  R.chunks.reconcile()
end
script.on_event(E.on_surface_created, surface_added)
script.on_event(E.on_surface_imported, surface_added)
script.on_event(E.on_surface_renamed, reconcile_surfaces)
script.on_event(E.on_surface_cleared, function(event)
  local index = event.surface_index
  R.chunks.forget(index)
  R.pollution.forget(index)
  R.fire.forget(index)
  R.thunder.forget(index)
  R.sound.stop(index)
  R.visual.forget_surface(index)
  R.forecast.forget_surface(index)
  R.lightning.forget_radar_outages(index)
  R.jobs.purge(index)
  if R.surfaces.is_rain(index) then
    R.fire.reconcile(index)
    R.chunks.reconcile()
  end
end)
script.on_event(E.on_surface_deleted, function(event)
  R.players.invalidate()
  local index = event.surface_index
  retire_weather(index)
  R.solar.forget(index)
  R.pollution.forget(index)
  R.chunks.forget(index)
  R.lightning.forget_radar_outages(index)
  R.jobs.purge(index)
  R.surfaces.rebuild()
  R.combat.sync()
  R.enemies.sync()
  R.dark.cleanup()
end)

script.on_event(E.on_chunk_generated, function(event)
  local index = event.surface.index
  if not R.surfaces.is_rain(index) then return end
  R.chunks.on_chunk_generated(index, event.position)
end)

script.on_event(E.on_chunk_deleted, function(event)
  local index = event.surface_index
  if not R.surfaces.is_rain(index) then return end
  R.chunks.on_chunk_deleted(index, event.positions)
end)

script.on_event(defines.events.on_prain_fire_created, R.fire.on_created)
script.on_event(E.on_trigger_created_entity, R.fire.on_marker)

script.on_nth_tick(R.forecast.CHECK, function() R.forecast.check() end)
script.on_nth_tick(R.enemies.CHECK, function() R.enemies.sync() end)
script.on_event(E.on_research_finished, function(event) R.forecast.on_research(event, true) end)
script.on_event(E.on_research_reversed, function(event) R.forecast.on_research(event, false) end)
script.on_event(E.on_force_created, R.forecast.reconcile)
script.on_event(E.on_force_reset, function(event)
  R.enemies.on_reset(event)
  R.forecast.reconcile(event)
end)
script.on_event(E.on_technology_effects_reset, R.enemies.on_reset)

commands_module.register()

local function surface_of(index)
  if type(index) ~= "number" or not R.surfaces.is_rain(index) then return nil end
  return index
end

remote.add_interface("paranoidal-rain", {
  get_base_solar_power = R.solar.base_power,
  -- Temporary radar ownership shared with the optional BnL magnetic anomaly.
  radar_lightning_claim = R.lightning.radar_lightning_claim,
  -- true/false for a rain surface, nil for others
  is_raining = function(index)
    if not surface_of(index) then return nil end
    return storage.cfg.enabled and R.weather.is_raining(index) or false
  end,
  -- "clear" | "drizzle" | "rain" | "heavy" | "storm" | "monsoon"
  stage = function(index)
    if not surface_of(index) or not storage.cfg.enabled then return "clear" end
    return R.weather.stage(index)
  end,
  time_left = function(index)
    if not surface_of(index) or not storage.cfg.enabled then return nil end
    return R.weather.time_left(index)
  end,
  -- How many times slower hazards (burning tanks, fuses, ammunition cook-off) develop: >1 while it rains.
  hazard_slowdown = function(index)
    if not surface_of(index) or not storage.cfg.enabled or not R.weather.is_raining(index) then return 1 end
    return storage.cfg.hazard_slowdown
  end,
  -- Dynamic Rain compatible: phase "wet"/"dry", duration in ticks, options {intensity, thunderstorm,
  -- fire_quench, pollution_cleanup_per_minute, pollution_max_chunks_per_tick}.
  start_phase = function(index, phase, duration_ticks, options)
    if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > 4294967295 then return false end
    if phase ~= "wet" and phase ~= "dry" then return false end
    if options ~= nil and type(options) ~= "table" then return false end
    local duration = duration_ticks == nil and 3600 or tonumber(duration_ticks)
    if not duration or duration ~= duration or duration < 1 or duration > 9007199254740991 - game.tick then return false end
    local surface = game.get_surface(index)
    if not surface or surface.platform then return false end
    local known = R.surfaces.is_rain(index)
    if R.weather.start_phase(index, phase, math.floor(duration), options) == false then return false end
    if not surface.valid or not R.surfaces.is_rain(index) then return false end
    if not known then R.chunks.reconcile() end
    R.fire.reconcile(index)
    prune_weather_jobs()
    return true
  end,
  get_events = function()
    return { on_phase_changed = events.on_phase_changed, on_rain_pollution_cleaned = events.on_rain_pollution_cleaned,
      on_lightning_strike = events.on_lightning_strike }
  end,
})
