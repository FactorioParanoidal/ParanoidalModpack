script.on_init(function()
  for _, surface in pairs(game.surfaces) do
    if not surface.platform then
      surface.generate_with_lab_tiles = true
      surface.clear()
    end
  end

  for _, planet in pairs(game.planets) do
    if not planet.surface then
      local surface = planet.create_surface()
      surface.generate_with_lab_tiles = true
    end
  end

  for _, force in pairs(game.forces) do
    force.research_all_technologies()
  end
end)

script.on_event(defines.events.on_player_created, function(event)
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then return end

  local character = player.character
  player.character = nil
  if character and character.valid then
    character.destroy()
  end

  player.cheat_mode = true
  if player.controller_type ~= defines.controllers.editor then player.toggle_map_editor() end
  game.tick_paused = false

  player.print{"messages.universe-of-sandboxes-intro"}
end)