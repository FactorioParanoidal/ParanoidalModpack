data:extend({
  { type = "custom-input", name = "ptt-toggle", key_sequence = "CONTROL + T", action = "lua" },
  -- Fires with the game's own "focus search" key; not listed separately in the controls settings.
  { type = "custom-input", name = "ptt-focus-search", key_sequence = "", linked_game_control = "focus-search",
    action = "lua" },
  -- Toolbar button: render the 108 px flask at 32 px like the GUI Unifier icons.
  { type = "sprite", name = "ptt-toolbar-button", filename = "__paranoidal-tech-tree__/graphics/toolbar-flask.png",
    width = 108, height = 108, scale = 32 / 108, flags = {"gui-icon"}, priority = "extra-high-no-scale" },
})
-- Do not intercept the mouse wheel or movement keys. Native scroll panes own scrolling.
-- Evolution icon of the path panel (the same picture as the evolution note of technologies).
if mods["zzzparanoidal"] then
  data:extend({
    { type = "sprite", name = "ptt-evolution", filename = "__zzzparanoidal__/graphics/research-evolution-icon.png",
      size = 64, flags = {"gui-icon"} },
  })
end
