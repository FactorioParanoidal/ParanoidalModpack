local selector = {}
local names = minime_gui_names.selector
local buttons, frames, flows = names.buttons, names.frames, names.flows
local button_prefix, camera_prefix = minime.character_button_prefix, minime.character_preview_prefix
local shortcut = minime.toggle_gui_input_shortcut_name
local modes = {{minime.godmode_button_name, "god", "god_mode"}, {minime.editor_button_name, "editor", "editor_mode"}}

local function context(value)
  local player = minime.ascertain_player(value)
  if player then return player, mod.player_data and mod.player_data[player.index], player.gui.screen[frames.main] end
end

local function existing_buttons(player)
  local top = player.gui.top
  return top.mod_gui_button_flow or (top.mod_gui_top_frame and top.mod_gui_top_frame.mod_gui_inner_frame)
end

local function set_toggle(player, enabled)
  local row = existing_buttons(player)
  local button = row and row[buttons.toggle_gui]
  if button then
    button.enabled = enabled
    button.tooltip = {enabled and "minime-GUI.toggle-char-selector-button-tooltip" or
      "minime-GUI.toggle-char-selector-button-tooltip-hidden"}
  end
end

function selector.create_toggle_button(value)
  local player, data = context(value)
  if not minime.character_selector or not data or not data.settings or data.settings.toggle_gui_with ~= "button" then return end
  local row = mod_gui.get_button_flow(player)
  if not row[buttons.toggle_gui] then
    row.add{type = "sprite-button", name = buttons.toggle_gui, sprite = "toggle-char-selector-gui",
      style = "minime_toggle_button_in_flow"}
  end
  set_toggle(player, not data.suspended)
end

function selector.remove_toggle_button(value)
  local player = minime.ascertain_player(value)
  local row = player and existing_buttons(player)
  local button = row and row[buttons.toggle_gui]
  if not button then return end
  button.destroy()
  -- Do not create a mod-gui frame just to remove a missing button, or destroy
  -- the shared top-level GUI when a legacy button flow was in use.
  if row.name == "mod_gui_inner_frame" and #row.children == 0 then
    local parent = row.parent
    row.destroy()
    if parent and parent.valid and parent.name == "mod_gui_top_frame" and #parent.children == 0 then parent.destroy() end
  end
end

function selector.make_gui_character_pages(value) return minime_gui.make_gui_character_pages(value) end

function selector.get_character_gui_page(value)
  local _, data = context(value)
  local index = data and data.gui_character_pages_lookup
  if not index then return 1 end
  local active = index[data.last_character]
  if active then return active end
  local detached = data.detached_character
  if detached and detached.valid then
    local base = minime_character.get_character_basename(detached)
    return index[base or detached.name] or 1
  end
  return 1
end

function selector.toggle_character_page_entities(value, page, active)
  local player, data = context(value)
  local choices = data and data.gui_character_pages and data.gui_character_pages[page]
  if not choices then return end
  local rooms = minime_surfaces.preview_rooms
  for _, name in ipairs(choices) do
    local preview = rooms.get(name, player.index)
    if preview and preview.disabled_by_script == active then preview.disabled_by_script = not active end
  end
end

local function set_shortcut(player, visible)
  if prototypes.shortcut[shortcut] and player.is_shortcut_available(shortcut) and player.is_shortcut_toggled(shortcut) ~= visible then
    player.set_shortcut_toggled(shortcut, visible)
  end
end

local function visible_count(data)
  local pages = data.gui_character_pages
  if #pages == 0 then return 0 end
  return (#pages - 1) * minime_gui.characters_per_page + #pages[#pages]
end

local function character_tooltip(count)
  if count == 1 then return {"minime-GUI.disabled-button-tooltip-single-button"} end
  if count == 2 then return {"minime-GUI.disabled-button-tooltip"} end
  return {"minime-GUI.disabled-button-tooltip-plural"}
end

local function set_button(button, enabled, style, tooltip)
  if not button then return end
  if button.enabled ~= enabled then button.enabled = enabled end
  if button.style.name ~= style then button.style = style end
  button.tooltip = tooltip
end

local function update_choices(data, grid, page)
  local count = visible_count(data)
  for _, name in ipairs(data.gui_character_pages[page] or minime.EMPTY_TAB) do
    local active = name ~= data.last_character
    local button = grid[button_prefix..name]
    local camera = grid[camera_prefix..name]
    local tip = not active and character_tooltip(count) or mod.minime_characters[name].loc_name
    set_button(button, active, active and "minime_character_button_on" or "minime_button_off", tip)
    if button then button.style.maximal_width = 160 end
    if camera then camera.enabled, camera.tooltip = active, tip end
  end
end

-- Only the displayed page owns GUI cameras. Preview characters are retained in
-- their private rooms, but at most one page per player runs idle animations.
local function show_page(player, data, frame)
  local area = frame[frames.characters]
  local page = data.character_gui_page
  local list = data.gui_character_pages[page]
  area.clear()
  if not list then return end
  local width = minime_gui.characters_per_page
  local grid = area.add{type = "table", name = names.character_page_prefix..page, column_count = width}
  local scale = minime.minime_character_scale or 1
  for slot = 1, width do
    local name = list[slot]
    local entity = name and minime_surfaces.preview_rooms.get(name, player.index)
    if entity and entity.valid then
      entity.disabled_by_script = not frame.visible
      local pos = entity.position
      local camera = grid.add{type = "camera", name = camera_prefix..name, zoom = 2 / scale,
        position = {pos.x, pos.y - 0.75 * scale}, surface_index = entity.surface.index}
      camera.style.size = 160
    else
      minime_gui.make_spacer(grid, minime.character_placeholder_prefix..slot, 160)
    end
    grid.style.column_alignments[slot] = "center"
  end
  for i, name in ipairs(list) do
    if grid[camera_prefix..name] then
      grid.add{type = "button", name = button_prefix..name, caption = mod.minime_characters[name].loc_name,
        style = "minime_character_button_on"}
    else
      minime_gui.make_spacer(grid, minime.character_placeholder_prefix..(width + i), 160)
    end
  end
  update_choices(data, grid, page)
end

function selector.preview_changed(value, name)
  local player, data, frame = context(value)
  if frame and data and data.gui_character_pages_lookup and data.gui_character_pages_lookup[name] == data.character_gui_page then
    show_page(player, data, frame)
  end
end

local function navigation(frame)
  local bottom = frame[flows.bottom]
  local pane = bottom and bottom[flows.character_pages]
  return pane and pane[flows.character_page_selector]
end

local function sync_navigation(row, page, last)
  if not row then return end
  local dropdown = row[names.dropdown_list]
  if dropdown.selected_index ~= page then dropdown.selected_index = page end
  set_button(row[buttons.previous], page > 1, page > 1 and "minime_arrow_button_on" or "minime_arrow_button_off",
    {"minime-GUI.preview-page-previous-tooltip"})
  set_button(row[buttons.next], page < last, page < last and "minime_arrow_button_on" or "minime_arrow_button_off",
    {"minime-GUI.preview-page-next-tooltip"})
end

function selector.update_page_selector_buttons(event)
  local player, data, frame = context(event.player_index)
  if not frame or not data or data.suspended then return end
  local row = navigation(frame)
  local element = event.element
  if not row or element.parent ~= row then return end
  local current, last = data.character_gui_page, #data.gui_character_pages
  if last < 1 then return end
  local page = current
  if element.name == names.dropdown_list then page = element.selected_index
  elseif element.name == buttons.previous then page = current - 1
  elseif element.name == buttons.next then page = current + 1 end
  if page < 1 or page > last then page = current end
  if page ~= current then
    selector.toggle_character_page_entities(player, current, false)
    data.character_gui_page = page
    show_page(player, data, frame)
  end
  sync_navigation(row, page, last)
end
selector.on_gui_selection_state_changed = selector.update_page_selector_buttons

local function build_bottom(player, data, frame)
  local show_modes = player.admin and mod.map_settings.show_removal_buttons
  local total, count = table_size(data.available_characters), visible_count(data)
  local pages = data.gui_character_pages
  if not show_modes and total < 2 then return end
  local row = frame.add{type = "flow", name = flows.bottom, direction = "horizontal"}
  local function pane(name, caption)
    return minime_gui.make_flow{parent = row, name = name, caption = {"minime-GUI."..caption}}
  end
  if show_modes then
    local group = pane(flows.removal, "gui-name-charremoval-caption")
    local actions = group.add{type = "flow", name = flows.removal_buttons, direction = "horizontal"}
    for _, mode in ipairs(modes) do
      actions.add{type = "button", name = button_prefix..mode[1], style = "minime_nocharacter_button_on",
        caption = {"minime-GUI."..mode[2].."-mode-button-caption"}}
    end
    if total > 1 then minime_gui.make_spacer(row, flows.removal.."-"..names.spacer, 25) end
  end
  if total > 1 then
    local group = pane(flows.toggle_available, "gui-name-available-toggle-caption")
    group.add{type = "sprite-button", name = buttons.toggle_available_gui, style = "minime_toggle_button_in_gui",
      caption = {"minime-GUI.toggle-available-list-button-caption", count, total},
      tooltip = {"minime-GUI.toggle-available-list-button-tooltip", {"minime-GUI.toggle-char-selector-button-caption"}}}
  end
  if #pages < 2 then return end
  minime_gui.make_spacer(row, buttons.toggle_available_gui.."-"..names.spacer, 15)
  local info = pane(flows.info, "gui-name-infoframe-caption")
  local label = info.add{type = "label", name = names.labels.current_char}
  label.style.maximal_width, label.style.single_line = 200, false
  minime_gui.make_spacer(row, names.labels.current_char.."-"..names.spacer, 15)
  local group = pane(flows.character_pages, "gui-name-pageselector-caption")
  local controls = group.add{type = "flow", name = flows.character_page_selector, direction = "horizontal"}
  local function arrow(name, direction)
    controls.add{type = "sprite-button", name = name, sprite = "utility/"..direction.."_arrow",
      style = "minime_arrow_button_on", mouse_button_filter = {"left"}}
  end
  arrow(buttons.previous, "left")
  local items = {}
  for page, choices in ipairs(pages) do
    local first = (page - 1) * minime_gui.characters_per_page + 1
    items[page] = {"minime-GUI.gui-name-gui-page-characters", first, first + #choices - 1, count}
  end
  controls.add{type = "drop-down", name = names.dropdown_list, items = items,
    selected_index = data.character_gui_page, tooltip = {"minime-GUI.preview-page-dropdown-tooltip"}}
  arrow(buttons.next, "right")
  sync_navigation(controls, data.character_gui_page, #pages)
end

local function update_bottom(player, data, frame)
  local row = frame[flows.bottom]
  if not row then return end
  local group = row[flows.removal]
  local permitted = player.admin and mod.map_settings.show_removal_buttons
  if group then
    group.visible = permitted == true
    local mode_buttons = group[flows.removal_buttons]
    local count = visible_count(data)
    for _, mode in ipairs(modes) do
      local enabled = not data[mode[3]]
      local tip = enabled and {"minime-GUI."..mode[2].."-mode-button-tooltip-enabled"} or
        {count > 1 and "minime-GUI.disabled-removal-button-tooltip-plural" or "minime-GUI.disabled-removal-button-tooltip"}
      set_button(mode_buttons[button_prefix..mode[1]], enabled, enabled and "minime_nocharacter_button_on" or "minime_button_off", tip)
    end
  end
  local info = row[flows.info]
  if info then
    local skin = mod.minime_characters[data.last_character]
    local caption = skin and skin.loc_name or ""
    if not skin and not permitted then
      if data.editor_mode then caption = {"minime-GUI.editor-mode-button-caption"}
      elseif data.god_mode then caption = {"minime-GUI.god-mode-button-caption"} end
    end
    info[names.labels.current_char].caption = caption
  end
end

function selector.init_gui(value)
  local player, data = context(value)
  if not player then return end
  if not minime.character_selector then return selector.remove_gui(player) end
  if not data or not player.connected then return end
  if not data.gui_character_pages then minime_gui.make_gui_character_pages(player) end
  if not data.gui_character_pages[data.character_gui_page] then data.character_gui_page = selector.get_character_gui_page(player) end
  if data.settings and data.settings.toggle_gui_with == "button" then selector.create_toggle_button(player)
  else selector.remove_toggle_button(player) end
  local visible = data.show_character_list and not data.suspended or false
  local frame = minime_gui.window(player, names, "mod-name.minime", visible)
  local area = frame.add{type = "frame", name = frames.characters, caption = {"minime-GUI.gui-name-charselector-caption"},
    direction = "vertical", style = "inside_shallow_frame_with_padding"}
  area.style.use_header_filler = false
  show_page(player, data, frame)
  build_bottom(player, data, frame)
  update_bottom(player, data, frame)
  set_shortcut(player, visible)
  return frame
end

function selector.gui_update(value, page)
  if not minime.character_selector then return end
  local player, data, frame = context(value)
  if not data or not player.connected or not data.gui_character_pages then return end
  if not frame then return selector.init_gui(player) end
  page = page or data.character_gui_page
  local area = frame[frames.characters]
  local grid = area and page and area[names.character_page_prefix..page]
  if grid then update_choices(data, grid, page) end
  update_bottom(player, data, frame)
end

local function display(player, data, frame, visible)
  if frame then frame.visible = visible end
  if data and data.character_gui_page then selector.toggle_character_page_entities(player, data.character_gui_page, visible) end
  set_shortcut(player, visible)
end

function selector.hide_gui(value)
  local player, data, frame = context(value)
  if not player then return end
  -- show_character_list remains the user's choice across nested hides.
  set_toggle(player, false)
  display(player, data, frame, false)
end

function selector.unhide_gui(value)
  local player, data, frame = context(value)
  if not player or not data or not minime.character_selector then return end
  set_toggle(player, true)
  if frame then display(player, data, frame, data.show_character_list == true) end
end

function selector.remove_gui(value)
  local player, data, frame = context(value)
  if not player then return end
  selector.remove_toggle_button(player)
  if frame then
    display(player, data, frame, false)
    frame.destroy()
  end
end

function selector.gui_toggle(value)
  local player, data, frame = context(value)
  if not data or data.suspended or not minime.character_selector then return end
  frame = frame or selector.init_gui(player)
  if not frame then return end
  local visible = not frame.visible
  data.show_character_list = visible
  display(player, data, frame, visible)
  if visible then
    selector.gui_update(player)
    frame.bring_to_front()
  end
end

function selector.on_gui_click(event)
  local player, data, frame = context(event.player_index)
  if not player or not data or data.suspended then return end
  local element, name = event.element, event.element.name
  if name == buttons.toggle_gui then return selector.gui_toggle(player) end
  if not frame or not frame.visible then return end
  if name == buttons.toggle_available_gui then minime_gui.available.gui_toggle(player)
  elseif name == buttons.main_frame_close then selector.gui_toggle(player)
  elseif name == buttons.previous or name == buttons.next then selector.update_page_selector_buttons(event)
  elseif minime.prefixed(name, button_prefix) then
    local parent = element.parent
    minime_gui.select_character(player, name, parent and parent.name == flows.removal_buttons)
  elseif minime.prefixed(name, camera_prefix) then
    minime_gui.select_character(player, button_prefix..name:sub(#camera_prefix + 1), false)
  end
end

return selector
