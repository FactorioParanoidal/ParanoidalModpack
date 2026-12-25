mod_gui = require("mod-gui")
minime_gui_names = require("gui_stuff.gui_element_names")
local gui = {characters_per_page = 5}
gui.available = require("gui_stuff.gui_available_chars")
gui.selector = require("gui_stuff.gui_char_selector")
local roots = {[minime_gui_names.available.frames.main] = true, [minime_gui_names.selector.frames.main] = true}

function gui.make_spacer(parent, name, width)
  local spacer = parent.add{type = "empty-widget", name = name}
  local style = spacer.style
  style.minimal_width = 5
  style.maximal_width = width or 200
  style.natural_width = style.maximal_width
  style.horizontally_squashable = true
  return spacer
end

function gui.make_flow(spec)
  local flow = spec.parent.add{type = "flow", name = spec.name, direction = spec.direction or "vertical"}
  if spec.caption then
    flow.add{type = "label", name = "title", caption = spec.caption, style = "frame_title", ignored_by_interaction = true}
  end
  return flow
end

function gui.owned_window(player, name)
  local frame = player and player.gui.screen[name]
  if frame and frame.valid and frame.get_mod() == script.mod_name and frame.type == "frame" then return frame end
end

-- Keep an existing draggable frame and its position. Only replace the contents
-- when the underlying set of choices changed, not on every toggle or click.
function gui.window(player, names, title, visible)
  local screen = player.gui.screen
  local frame = gui.owned_window(player, names.frames.main)
  if not frame and screen[names.frames.main] then return end
  if frame then frame.clear()
  else
    frame = screen.add{type = "frame", name = names.frames.main, direction = "vertical", visible = false}
    frame.auto_center = true
  end
  frame.visible = visible == true
  local header = gui.make_flow{parent = frame, name = "header", caption = {title}, direction = "horizontal"}
  header.style.vertically_stretchable = false
  header.title.drag_target = frame
  local space = header.add{type = "empty-widget", name = "dragspace", style = "draggable_space_header"}
  space.drag_target = frame
  space.style.horizontally_stretchable = true
  space.style.vertically_stretchable = true
  header.add{type = "sprite-button", name = names.buttons.main_frame_close, style = "frame_action_button",
    sprite = "utility/close", mouse_button_filter = {"left"}}
  return frame
end

function gui.make_gui_character_pages(value)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data and mod.player_data[player.index]
  if not data then return end
  local available, order = gui.available.init_player_character_list(player)
  local pages, lookup, page = {}, {}, nil
  for _, name in ipairs(order) do
    if available[name] then
      if not page or #page == gui.characters_per_page then
        page = {}
        pages[#pages + 1] = page
      end
      page[#page + 1] = name
      lookup[name] = #pages
    end
  end
  data.gui_character_pages, data.gui_character_pages_lookup = pages, lookup
  if not pages[data.character_gui_page] then data.character_gui_page = gui.selector.get_character_gui_page(player) end
end

function gui.init_guis(value)
  local player = minime.ascertain_player(value)
  if not player or not player.connected then return end
  gui.available.init_gui(player)
  gui.selector.init_gui(player)
end

function gui.remove_gui(player)
  gui.available.remove_gui(player)
  gui.selector.remove_gui(player)
end

function gui.disable_guis(player)
  gui.available.hide_gui(player)
  gui.selector.hide_gui(player)
end

function gui.enable_guis(player)
  gui.available.unhide_gui(player)
  gui.selector.unhide_gui(player)
end

function gui.select_character(player, clicked, removal)
  local data = mod.player_data[player.index]
  if not data or data.suspended or not minime.prefixed(clicked, minime.character_button_prefix) then return false end
  -- Native remote view, spectator and cutscene controllers can't accept a
  -- switch. Leave the selected tile alone. SE has its own exit protocol.
  if not (data.SE_nav_view or minime_character.can_switch(player)) then return false end
  local name = clicked:sub(#minime.character_button_prefix + 1)
  local previous, god, editor_mode = data.last_character, data.god_mode, data.editor_mode
  if removal then
    if not player.admin or not mod.map_settings.show_removal_buttons then return false end
    local editor = name == minime.editor_button_name
    if not editor and name ~= minime.godmode_button_name then return false end
    if editor and data.SE_nav_view and not minime_player.stop_SE_remote_view(player, {keep_detached_character = true}) then
      return false
    end
    data.last_character = ""
    data.god_mode = not editor or nil
    data.editor_mode = editor or nil
  else
    if not mod.minime_characters[name] or not data.available_characters[name] or
        data.gui_character_pages_lookup[name] ~= data.character_gui_page then return false end
    data.last_character = name
    if data.SE_nav_view and not minime_player.stop_SE_remote_view(player, {keep_last_character = true}) then
      data.last_character = previous
      return false
    end
  end
  if not minime_character.can_switch(player) then
    data.last_character, data.god_mode, data.editor_mode = previous, god, editor_mode
    return false
  end
  if not minime_character.switch_characters(player) then return false end
  if data.settings.close_gui_on_selection and data.show_character_list then gui.selector.gui_toggle(player) end
  return true
end

local function owned(event, prefix)
  local element = event.element
  if not (element and element.valid and element.enabled and minime.prefixed(element.name, prefix)) then return end
  if element.get_mod() ~= script.mod_name then return end
  local data = mod.player_data and mod.player_data[event.player_index]
  if data and not data.suspended then return element end
end

function gui.on_gui_click(event)
  local element = owned(event, minime.mod_elements_prefix)
  if not element then return end
  if minime.prefixed(element.name, minime.available_chars_prefix) then gui.available.on_gui_click(event)
  elseif minime.prefixed(element.name, minime.character_selector_prefix) then gui.selector.on_gui_click(event)
  else return end
  -- A handler may have rebuilt or closed its own frame.
  while element and element.valid and not roots[element.name] do element = element.parent end
  if element and element.valid and element.visible then element.bring_to_front() end
end

function gui.on_gui_selection_state_changed(event)
  local element = owned(event, minime.character_page_button_prefix)
  if element and element.name == minime_gui_names.selector.dropdown_list then gui.selector.on_gui_selection_state_changed(event) end
end

function gui.on_gui_checked_state_changed(event)
  if owned(event, minime_gui_names.available.prefixes.checkboxes) then gui.available.on_gui_checked_state_changed(event) end
end

return gui
