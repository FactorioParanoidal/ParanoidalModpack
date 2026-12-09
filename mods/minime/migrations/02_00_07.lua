minime.entered_file()

------------------------------------------------------------------------------------
--         Disable checkbox for current character in available chars GUIs!        --
------------------------------------------------------------------------------------
local p_data, char

mod = storage

minime.writeDebugNewBlock("Updating checkboxes in 'available characters' GUI!")
for p, player in pairs(game.players) do
  p_data = storage.player_data and storage.player_data[p]
  char = player.character

  minime.writeDebugNewBlock("Update checkboxes in GUI of %s?",
                            {minime.argprint(player)})
  if p_data and char and char.valid then
    minime.writeDebug("Да!")
    -- With the selector off, the first missing window triggers cleanup for *all* players.
    -- Still update windows encountered before that point; if all are open, keep them all.
    local clears_all = false
    if not minime.character_selector then
      local frame = player.gui.screen[minime_gui_names.available.frames.main]
      clears_all = not (frame and frame.valid)
    end
    minime_gui.available.update_all_checkboxes(player)
    if clears_all then break end
  else
    minime.writeDebug("No: %s!", {
      p_data and  "у игрока нет действительного персонажа" or
                  "для игрока не сохранены данные"
    })
  end
end

minime.entered_file("leave")
