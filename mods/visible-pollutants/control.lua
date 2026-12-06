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

script.on_init(function()
  Settings.update_caches()
  Settings.startup_settings_changed()
  Sprite.init_storage()
  Pollution.init_storage()
  Proximity.init_storage()
  Proximity.add_sprites_near_players()
  Solar.init_storage()
  Solar.full_synchronize()
end)

---@param event ConfigurationChangedData
script.on_configuration_changed(function(event)
  Settings.update_caches()
  Settings.startup_settings_changed()
  EdgeSmog.hide_all()
  Sprite.init_storage()
  Pollution.init_storage()
  Proximity.init_storage()
  Proximity.add_sprites_near_players()
  Solar.init_storage()
  Solar.full_synchronize()
end)

---@param event EventData.on_runtime_mod_setting_changed
script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  local setting = event.setting
  if setting == Settings.EdgeSmog then
    if event.player_index then EdgeSmog.remove(event.player_index) end
    return
  end
  if event.setting_type ~= "runtime-global" or string.sub(setting, 1, #script.mod_name + 1) ~= script.mod_name .. "-" then return end
  Settings.update_caches()
  if setting == Settings.MinConsideredPollution or setting == Settings.MaxConsideredPollution
      or setting == Settings.PollutionRangeExponent then
    Sprite.invalidate_pollution_samples()
    Proximity.rescan_visible_area()
    EdgeSmog.hide_all()
  end
  Solar.on_setting_changed(setting)
end)

script.on_load(function()
  Settings.update_caches()
end)

---@param event EventData.on_player_joined_game
script.on_event(defines.events.on_player_joined_game, function(event)
  Proximity.add_sprites_near_player(game.players[event.player_index])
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

script.on_event({ defines.events.on_gui_opened, defines.events.on_player_cursor_stack_changed }, function(event)
  if storage.edge_smog_players then EdgeSmog.hide(event.player_index) end
end)

script.on_nth_tick(Proximity.ContextPollInterval, function()
  local player = Proximity.poll_camera()
  if player then EdgeSmog.update(player) end
end)

---@param event EventData.on_tick
script.on_nth_tick(Sprite.SpriteUpdateInterval, function(event)
  Proximity.discover_sprites()
  Sprite.cleanup_expired()
  local finished = Sprite.incrementally_update_sprites_in_queue()
  if finished then
    Sprite.queue_sprites_for_update()
  end
end)

---@param event EventData.on_robot_built_entity
script.on_event(defines.events.on_robot_built_entity, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_placed(event.entity)
end, { { filter = "type", type = "solar-panel" } })

---@param event EventData.on_built_entity
script.on_event(defines.events.on_built_entity, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_placed(event.entity)
end, { { filter = "type", type = "solar-panel" } })

---@param event EventData.script_raised_built
script.on_event(defines.events.script_raised_built, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_placed(event.entity)
end, { { filter = "type", type = "solar-panel" } })

---@param event EventData.script_raised_revive
script.on_event(defines.events.script_raised_revive, function(event)
  if not Solar.OcclusionEnabled then return end
  Solar.on_panel_placed(event.entity)
end, { { filter = "type", type = "solar-panel" } })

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

script.on_event(defines.events.on_surface_deleted, function(event)
  Sprite.on_surface_deleted(event.surface_index)
  storage.pollutant_color_by_surface[event.surface_index] = nil
  Proximity.on_surface_deleted(event.surface_index)
  Solar.on_surface_deleted(event.surface_index)
end)

---@param event EventData.on_tick
script.on_nth_tick(Solar.ChunkUpdateInterval, function(event)
  if not Solar.OcclusionEnabled then return end
  local finished = Solar.incrementally_update_chunks_in_queue()
  if finished then
    Solar.queue_chunks_for_update()
  end
end)
