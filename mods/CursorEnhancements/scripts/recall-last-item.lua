local util = require("scripts.util")

--- @param e EventData.CustomInputEvent
local function on_recall_last_item(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  local last_item = storage.last_item[e.player_index]
  if not last_item then
    return
  end

  local current = util.resolve_cursor_item(last_item)
  if not current then
    storage.last_item[e.player_index] = nil
    return
  end
  util.set_resolved_cursor(player, current, last_item.number)
end

--- @param e EventData.on_player_cursor_stack_changed
local function on_player_cursor_stack_changed(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  local item, number = util.get_cursor_item(player)
  if not item or item.name.has_flag("only-in-cursor") then return end
  storage.last_item[e.player_index] = {name = item.name.name, quality = item.quality.name, number = number}
end

local recall_last_item = {}

recall_last_item.on_init = function()
  --- @type table<uint, ItemWithQualityID?>
  storage.last_item = {}
end

recall_last_item.on_configuration_changed = function()
  storage.last_item = storage.last_item or {}
  for index, item in pairs(storage.last_item) do
    if not game.get_player(index) or not util.resolve_cursor_item(item) then storage.last_item[index] = nil end
  end
end

recall_last_item.events = {
  [defines.events.on_player_removed] = function(e) storage.last_item[e.player_index] = nil end,
  ["cen-recall-last-item"] = on_recall_last_item,
  [defines.events.on_player_cursor_stack_changed] = on_player_cursor_stack_changed,
}

return recall_last_item
