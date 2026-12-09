minime.entered_file()

-- Upgrade a recorded vanilla backup once. If it is missing, snapshot the live
-- character instead. make_dummy owns the transfer and the retirement of a donor.
if storage.player_data then
  for index, player in pairs(game.players) do
    local data = storage.player_data[index] or {}
    storage.player_data[index] = data
    if (data.dummy and data.dummy.valid) or player.character then
      data.dummy = minime_player.make_dummy(player, true)
    end
  end
end

minime.entered_file("leave")
