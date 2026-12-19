local available = {}
local names = minime_gui_names.available
local buttons, flows, prefix = names.buttons, names.flows, names.prefixes
local frame_name = names.frames.main
local actions = {
  {buttons.enable_all, "enable-all-button"}, {buttons.disable_all, "disable-all-button"},
  {buttons.toggle_all, "toggle-all-button"}, {buttons.apply, "apply-changes"},
}
local function locked(data, name)
  return name == "character" or data.last_character == name
end

local function order_names(list)
  local order = {}
  for name in pairs(list) do if name ~= "character" then order[#order + 1] = name end end
  table.sort(order)
  if list.character ~= nil then table.insert(order, 1, "character") end
  return order
end

-- Keep explicit false values. Pending edits survive closing the window, but
-- disappear when the skin is removed or becomes the active character.
function available.init_player_character_list(value)
  local player = minime.ascertain_player(value)
  local data = mod.player_data[player.index]
  local previous = data.available_characters or minime.EMPTY_TAB
  local list, hidden = {}, 0
  for name in pairs(mod.minime_characters) do
    local enabled = locked(data, name) or previous[name] ~= false
    list[name] = enabled
    if not enabled then hidden = hidden + 1 end
  end
  local order = order_names(list)
  if #order > 0 and hidden == #order then list[order[1]], hidden = true, hidden - 1 end
  data.available_characters, data.hidden_characters = list, hidden
  local pending = data.available_pending_changes
  if pending then
    for name, state in pairs(pending) do
      if list[name] == nil or locked(data, name) or list[name] == state then pending[name] = nil end
    end
    if not next(pending) then data.available_pending_changes = nil end
  end
  return list, order
end

function available.count_hidden_characters(value)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data[player.index]
  local hidden = 0
  for _, enabled in pairs(data and data.available_characters or minime.EMPTY_TAB) do
    if not enabled then hidden = hidden + 1 end
  end
  return hidden
end

local function stage(data, name, state)
  local pending = data.available_pending_changes
  if locked(data, name) or data.available_characters[name] == state then
    if pending then
      pending[name] = nil
      if not next(pending) then data.available_pending_changes = nil end
    end
  elseif data.available_characters[name] ~= nil then
    pending = pending or {}
    pending[name] = state
    data.available_pending_changes = pending
  end
end

local function displayed(data, name)
  local pending = data.available_pending_changes
  if pending and pending[name] ~= nil then return pending[name] end
  return data.available_characters[name]
end

local function controls(frame)
  local main = frame and frame[flows.main]
  local scroll = main and main[names.scrollpane.character_list]
  if scroll then return scroll[names.tables.character_list], main[flows.buttons] end
end

-- One pass handles every bulk operation and derives the button states from
-- what is displayed, not from stale committed values or two scans of children.
local function update(player, action)
  local frame = player.gui.screen[frame_name]
  local grid, side = controls(frame)
  local data = mod.player_data[player.index]
  if not (grid and side and data) then return end
  local some_on, some_off = false, false
  for name in pairs(data.available_characters) do
    local box = grid[prefix.checkboxes..name]
    if box then
      local fixed = locked(data, name)
      if fixed then
        stage(data, name, true)
      else
        if action == buttons.enable_all then stage(data, name, true)
        elseif action == buttons.disable_all then stage(data, name, false)
        elseif action == buttons.toggle_all then stage(data, name, not displayed(data, name)) end
      end
      local state = displayed(data, name)
      if box.state ~= state then box.state = state end
      if box.enabled == fixed then box.enabled = not fixed end
      box.tooltip = fixed and name ~= "character" and {"minime-GUI.available-list-disabled-checkbox-tooltip"} or nil
      if not fixed then
        if state then some_on = true else some_off = true end
      end
    end
  end
  local pending = data.available_pending_changes ~= nil
  local enabled = {some_off, some_on, some_on or some_off, pending}
  for i, spec in ipairs(actions) do
    local button = side[spec[1]]
    button.enabled = enabled[i]
    button.tooltip = enabled[i] and {"minime-GUI.available-list-"..spec[2].."-tooltip"} or nil
  end
  frame.header[buttons.main_frame_close].tooltip = pending and {"minime-GUI.available-list-close-button-tooltip"} or nil
end

function available.update_all_checkboxes(value)
  local player = minime.ascertain_player(value)
  if player and player.gui.screen[frame_name] then update(player) end
end

function available.remove_gui(value)
  local player = minime.ascertain_player(value)
  local frame = player and player.gui.screen[frame_name]
  if frame then frame.destroy() end
end

function available.init_gui(value, open)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data and mod.player_data[player.index]
  if not player or not data then return end
  if not minime.character_selector then return available.remove_gui(player) end
  local list = data.available_characters or available.init_player_character_list(player)
  if table_size(list) < 2 then
    data.show_available_character_list = false
    return available.remove_gui(player)
  end
  local visible = (open or data.show_available_character_list) and not data.suspended
  if not visible and not player.gui.screen[frame_name] then return end
  local frame = minime_gui.window(player, names, "minime-GUI.available-chars-frame-caption", visible)
  local main = minime_gui.make_flow{parent = frame, name = flows.main, direction = "horizontal"}
  main.style.vertical_align = "bottom"
  main.style.maximal_height = 500
  local scroll = main.add{type = "scroll-pane", name = names.scrollpane.character_list}
  local grid = scroll.add{type = "table", name = names.tables.character_list, column_count = 4}
  for i, name in ipairs(order_names(list)) do
    grid.add{type = "label", name = prefix.row_number..i, caption = i}
    grid.add{type = "sprite", name = prefix.sprites..name, sprite = "entity/"..name}
    local label = grid.add{type = "label", name = prefix.labels..name, caption = mod.minime_characters[name].loc_name}
    label.style.maximal_width = 400
    label.style.single_line = false
    grid.add{type = "checkbox", name = prefix.checkboxes..name, state = displayed(data, name)}
  end
  minime_gui.make_spacer(main, names.tables.character_list.."spacer", 100)
  local side = minime_gui.make_flow{parent = main, name = flows.buttons}
  for _, spec in ipairs(actions) do
    side.add{type = "button", name = spec[1], caption = {"minime-GUI.available-list-"..spec[2].."-caption"},
      style = "minime_character_button_on"}
  end
  update(player)
  return frame
end

function available.hide_gui(value)
  local player = minime.ascertain_player(value)
  local frame = player and player.gui.screen[frame_name]
  if frame then frame.visible = false end
end

function available.unhide_gui(value)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data and mod.player_data[player.index]
  if not data or not data.show_available_character_list then return end
  local frame = player.gui.screen[frame_name] or available.init_gui(player, true)
  if frame then frame.visible = true end
end

function available.gui_toggle(value)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data and mod.player_data[player.index]
  if not data or data.suspended or not minime.character_selector then return end
  local frame = player.gui.screen[frame_name]
  local show = not (frame and frame.visible)
  if not frame then frame = available.init_gui(player, true) end
  if not frame then return end
  frame.visible, data.show_available_character_list = show, show
  if show then frame.bring_to_front() end
end

local function apply(player, data)
  local pending = data.available_pending_changes
  if not pending then return end
  for name, enabled in pairs(pending) do
    if not locked(data, name) and mod.minime_characters[name] then
      data.available_characters[name] = enabled
      if not enabled then minime_player.remove_single_character_preview(player, name) end
    end
  end
  data.available_pending_changes, data.show_available_character_list = nil, false
  minime_player.refresh_selector(player)
end

function available.on_gui_click(event)
  local player = game.get_player(event.player_index)
  local frame = player and player.gui.screen[frame_name]
  if not frame or not frame.visible then return end
  local name = event.element.name
  if name == buttons.main_frame_close then available.gui_toggle(player)
  elseif name == buttons.apply then apply(player, mod.player_data[player.index])
  elseif name == buttons.enable_all or name == buttons.disable_all or name == buttons.toggle_all then update(player, name) end
end

function available.on_gui_checked_state_changed(event)
  local player = game.get_player(event.player_index)
  local frame = player and player.gui.screen[frame_name]
  if not frame or not frame.visible then return end
  local checkbox = event.element
  local grid = controls(frame)
  if not grid or checkbox.parent ~= grid or checkbox.type ~= "checkbox" then return end
  local name = checkbox.name:sub(#prefix.checkboxes + 1)
  if not mod.minime_characters[name] then return end
  stage(mod.player_data[player.index], name, checkbox.state)
  update(player)
end

return available
