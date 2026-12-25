local debug_chat = require("paranoidal-debug-chat")

-- The old legend and its styles have no active data-stage registration.
-- Retire only our own saved UI, without rebuilding it on every research.
local function retire(root, name)
  local element = root[name]
  if element and element.valid and element.get_mod() == script.mod_name then element.destroy() end
end
local function configuration_changed(event)
  for _, player in pairs(game.players) do
    local gui = player.gui
    retire(gui.top, "EMC_legend_Main")
    retire(gui.left, "EMC_legend_Main")
    retire(gui.left, "EMC_frame")
  end
  local change = event.mod_changes and event.mod_changes[script.mod_name]
  if not change then return end
  local old, new = change.old_version, change.new_version
  local message
  if not old and new then message = "Enhanced Map Colors установлен впервые: обновление цветов карты"
  elseif old and not new then message = "Enhanced Map Colors удалён: обновление цветов карты"
  elseif old and new and helpers.compare_versions(old, new) < 0 then
    message = "Enhanced Map Colors обновлён: обновление цветов карты"
  end
  if not message then return end
  debug_chat.print(message)
  for _, force in pairs(game.forces) do force.rechart() end
end
script.on_configuration_changed(configuration_changed)
