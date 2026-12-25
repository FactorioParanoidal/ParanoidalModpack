local function print_vegetation_disabled_warning(event)
  if not script.active_mods["nullius"] and settings.startup["alien-biomes-disable-vegetation"].value == "Enabled" then
    local player = game.get_player(event.player_index)
    if not player then return end
    storage.vegetation_warnings = storage.vegetation_warnings or {}
    if storage.vegetation_warnings[player.index] == player then return end
    storage.vegetation_warnings[player.index] = player
    player.print({"alien-biomes.vegetation-disabled-warning"})
  end
end
-- Called when the starting cutscene ends or is skipped
script.on_event({defines.events.on_cutscene_cancelled, defines.events.on_cutscene_finished}, print_vegetation_disabled_warning)
script.on_event(defines.events.on_player_removed, function(event)
  if storage.vegetation_warnings then storage.vegetation_warnings[event.player_index] = nil end
end)
require("scripts/reforged-geology")
require("scripts/habitat-fieldbook")
