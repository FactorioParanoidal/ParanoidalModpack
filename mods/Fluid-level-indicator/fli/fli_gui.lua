-- The relative frame belongs to the viewer, not to the storage tank. A change to
-- a shared tank, however, must reach every open picker for that same tank.
local picker = {}

local function frame(player)
  return player.gui.relative.fli_picker
end

function picker.close(player, expected_id)
  if not (player and player.valid) then return end
  local open = storage.fli_open
  if expected_id and open[player.index] ~= expected_id then return end
  open[player.index] = nil
  local root = frame(player)
  if root then root.destroy() end
end

function picker.open(player, entity)
  local id = entity.unit_number
  if not id or storage.flis[id] ~= entity then return end
  picker.close(player)
  local root = player.gui.relative.add{
    type = "frame", name = "fli_picker", direction = "vertical",
    anchor = {gui = defines.relative_gui_type.pipe_gui, position = defines.relative_gui_position.bottom},
  }
  root.add{type = "label", caption = {"fli.pick-indicator-type"}, tooltip = {"fli.pick-indicator-tooltip"}}
  root.add{
    type = "drop-down", name = "fli_dropdown",
    items = {{"fli.high-ideal"}, {"fli.mid-ideal"}, {"fli.low-ideal"}},
    selected_index = storage.flitype[id], enabled = player.force == entity.force,
    tooltip = {"fli.pick-indicator-tooltip"},
  }
  storage.fli_open[player.index] = id
end

function picker.refresh(id)
  local entity = storage.flis[id]
  for index, opened in pairs(storage.fli_open) do
    if opened == id then
      local player = game.get_player(index)
      local root = player and frame(player)
      local field = root and root.fli_dropdown
      if field and entity and entity.valid and player.opened == entity then
        field.selected_index = storage.flitype[id]
        field.enabled = entity.force == player.force
      elseif player then
        picker.close(player, id)
      else
        storage.fli_open[index] = nil
      end
    end
  end
end

function picker.selection(event)
  local element = event.element
  if not (element and element.valid and element.name == "fli_dropdown") then return end
  local player = game.get_player(event.player_index)
  local root = player and frame(player)
  if not (root and root.fli_dropdown == element) then return end
  local id = storage.fli_open[player.index]
  local entity = id and storage.flis[id]
  if not (entity and entity.valid and player.opened == entity and entity.force == player.force) then
    picker.close(player)
    return
  end
  return entity, element.selected_index
end

return picker
