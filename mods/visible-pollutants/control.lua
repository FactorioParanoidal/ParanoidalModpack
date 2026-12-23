Grid = require("scripts.grid")
Sprite = require("scripts.sprite")
Proximity = require("scripts.proximity")
Solar = require("scripts.solar")
Pollution = require("scripts.pollution")
Settings = require("scripts.settings")
local EdgeSmog = require("scripts.edge-smog")

-- Paranoidal portal-patch: refresh our factor when NightBrightness changes season.
remote.add_interface("visible-pollutants", {
  refresh_solar_multiplier = Solar.refresh_solar_multiplier,
  get_surface_status = Solar.get_surface_status,
})

local function configure(full)
  Settings.update_caches()
  Settings.refresh_chart(full)
  EdgeSmog.hide_all()
  Pollution.init_storage()
  if full or not storage.cloud_surfaces then
    Sprite.init_storage()
    Proximity.init_storage()
  else
    Sprite.refresh_surface_types()
    Sprite.invalidate_pollution_samples()
    Sprite.on_appearance_changed()
    Proximity.invalidate_important_cells()
    Proximity.rescan_visible_area()
  end
  Proximity.add_sprites_near_players()
  -- Other mods may silently replace panels during configuration. Checking the actual entities
  -- repairs registrations and refreshes the pollution curve; aggregate recomputation cannot.
  Solar.full_synchronize(not full)
end

script.on_init(function() configure(true) end)

---@param event ConfigurationChangedData
script.on_configuration_changed(function(event)
  configure(not storage.vp_chart_state or event.old_version ~= nil or event.migration_applied
    or next(event.migrations) ~= nil or event.mod_changes[script.mod_name] ~= nil)
end)

---@param event EventData.on_runtime_mod_setting_changed
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local setting = event.setting
  if setting == Settings.EdgeSmog then
    if event.player_index then
      EdgeSmog.remove(event.player_index)
      EdgeSmog.request(event.player_index)
    else
      for _, player in pairs(game.connected_players) do
        if player.mod_settings[setting].value then EdgeSmog.request(player.index) else EdgeSmog.remove(player.index) end
      end
    end
    return
  end
  if event.setting_type ~= "runtime-global" or string.sub(setting, 1, #script.mod_name + 1) ~= script.mod_name .. "-" then return end
  Settings.update_caches()
  if setting == Settings.MinConsideredPollution or setting == Settings.MaxConsideredPollution
      or setting == Settings.PollutionRangeExponent then
    Sprite.invalidate_pollution_samples()
    Proximity.rescan_visible_area()
    for index in pairs(storage.edge_smog_players or {}) do EdgeSmog.request(index) end
  end
  if setting == Settings.PollutionLayer or setting == Settings.MaxLifetimeMinutes then Sprite.on_appearance_changed() end
  Solar.on_setting_changed(setting)
end)

script.on_load(function()
  Settings.update_caches()
end)

---@param event EventData.on_player_joined_game
script.on_event(defines.events.on_player_joined_game, function(event)
  Proximity.on_player_joined(game.players[event.player_index])
  EdgeSmog.request(event.player_index)
end)

---@param event EventData.on_player_removed
script.on_event({ defines.events.on_player_removed, defines.events.on_player_left_game }, function(event)
  Proximity.remove_player_storage(event.player_index)
  EdgeSmog.remove(event.player_index)
end)

script.on_event({ defines.events.on_player_changed_surface,
  defines.events.on_player_controller_changed,
  defines.events.on_player_display_resolution_changed,
  defines.events.on_player_display_scale_changed,
  defines.events.on_player_display_density_scale_changed }, function(event)
  EdgeSmog.hide(event.player_index)
  EdgeSmog.request(event.player_index)
  Proximity.add_sprites_near_player(game.players[event.player_index])
end)

---@param event EventData.on_player_changed_position
script.on_event(defines.events.on_player_changed_position, function(event)
  local player = game.players[event.player_index]
  Proximity.add_sprites_near_player_if_moved(player)
  if storage.edge_smog_players then EdgeSmog.on_moved(player) end
end)

---@param event EventData.on_selected_entity_changed
script.on_event(defines.events.on_selected_entity_changed, function(event)
  local player = game.players[event.player_index]
  Proximity.ensure_camera_storage()
  Proximity.set_selections_for_player(player)
  if storage.edge_smog_players then EdgeSmog.on_selection_changed(player) end
end)

script.on_event(defines.events.on_gui_opened, function(event)
  if storage.edge_smog_players then EdgeSmog.hide(event.player_index) end
end)

script.on_event(defines.events.on_gui_closed, function(event)
  EdgeSmog.request(event.player_index)
end)

script.on_event(defines.events.on_player_cursor_stack_changed, function(event)
  if storage.edge_smog_players then EdgeSmog.hide(event.player_index) end
  EdgeSmog.request(event.player_index)
end)

script.on_nth_tick(Proximity.ContextPollInterval, function()
  local player = Proximity.poll_camera()
  if player then EdgeSmog.update(player) end
end)

---@param event EventData.on_tick
script.on_nth_tick(Sprite.SpriteUpdateInterval, function(event)
  EdgeSmog.service_requests(event.tick)
  EdgeSmog.animate(event.tick)
  Sprite.ensure_storage()
  Proximity.discover_sprites()
  Sprite.cleanup_expired()
  local finished = Sprite.incrementally_update_sprites_in_queue()
  if finished then
    Sprite.queue_sprites_for_update()
  end
end)

local function panel_placed(event)
  if Solar.OcclusionEnabled then Solar.on_panel_placed(event.entity) end
end
for _, id in ipairs({defines.events.on_built_entity, defines.events.on_robot_built_entity,
    defines.events.on_space_platform_built_entity, defines.events.script_raised_built, defines.events.script_raised_revive}) do
  script.on_event(id, panel_placed, { { filter = "type", type = "solar-panel" } })
end

---@param event EventData.script_raised_teleported
script.on_event(defines.events.script_raised_teleported, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_moved(event.entity)
end, { { filter = "type", type = "solar-panel" } })

---@param event EventData.on_entity_cloned
script.on_event(defines.events.on_entity_cloned, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_placed(event.destination)
end, { { filter = "type", type = "solar-panel" } })

---@param event EventData.on_object_destroyed
script.on_event(defines.events.on_object_destroyed, function(event)
  Solar.on_panel_destroyed(event.registration_number)
end)

script.on_event(defines.events.on_surface_renamed, function(event)
  if event.old_name == "nauvis" or event.new_name == "nauvis" then Solar.on_surface_renamed(event.surface_index) end
end)

script.on_event(defines.events.on_pre_surface_cleared, function(event)
  Solar.on_surface_clearing(event.surface_index)
end)

script.on_event(defines.events.on_surface_cleared, function(event)
  local index = event.surface_index
  Sprite.on_surface_cleared(index)
  storage.pollutant_color_by_surface[index] = nil
  Proximity.on_surface_deleted(index)
  for _, player in pairs(game.connected_players) do
    if player.surface.index == index then
      EdgeSmog.hide(player.index)
      EdgeSmog.request(player.index)
      Proximity.add_sprites_near_player(player)
    end
  end
  Solar.refresh_solar_multiplier(index)
end)

script.on_event(defines.events.on_surface_deleted, function(event)
  Sprite.on_surface_deleted(event.surface_index)
  storage.pollutant_color_by_surface[event.surface_index] = nil
  if storage.vp_chart_state then storage.vp_chart_state[event.surface_index] = nil end
  Proximity.on_surface_deleted(event.surface_index)
  Solar.on_surface_deleted(event.surface_index)
end)

script.on_nth_tick(Solar.ChunkUpdateInterval, Solar.step)
