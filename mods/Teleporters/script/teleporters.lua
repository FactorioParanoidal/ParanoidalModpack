local util = require("script/script_util")
local names = require("shared")
local teleporter_name = names.entities.teleporter
local teleporter_sticker = names.entities.teleporter_sticker
local jump_completed = script.generate_event_name()

remote.add_interface("paranoidal-teleporter-facts", {
  get_jump_completed_event = function() return jump_completed end,
})

local script_data =
{
  networks = {},
  rename_frames = {},
  button_actions = {},
  teleporter_map = {},
  teleporter_frames = {},
  player_linked_teleporter = {},
  to_be_removed = {},
  search_boxes = {},
  recent = {}
}

local preview_size = 256

local create_flash = function(surface, position)
  surface.create_entity{name = "teleporter-explosion", position = position}
  for k = 1, 3 do
    surface.create_entity{name = "teleporter-explosion-no-sound", position = position}
  end
end

local close_gui = function(frame)
  if not (frame and frame.valid) then return end
  util.deregister_gui(frame, script_data.button_actions)
  frame.destroy()
end

local get_rename_frame = function(player)
  local frame = script_data.rename_frames[player.index]
  if frame and frame.valid then return frame end
  script_data.rename_frames[player.index] = nil
end

local get_teleporter_frame = function(player)
  local frame = script_data.teleporter_frames[player.index]
  if frame and frame.valid then return frame end
  script_data.teleporter_frames[player.index] = nil
end

local unlink_teleporter
local make_rename_frame = function(player, caption)

  local teleporter_frame = get_teleporter_frame(player)
  local teleporters = script_data.networks[player.force.name]
  local param = teleporters and teleporters[caption]
  if not (teleporter_frame and param and param.teleporter.valid and param.teleporter.force == player.force
      and param.teleporter == script_data.player_linked_teleporter[player.index]) then return end
  local text = param.flying_text
  if not (text and text.valid) then return end
  teleporter_frame.ignored_by_interaction = true
  local gui = player.gui.screen
  local frame = gui.add{type = "frame", caption = {"rename-teleporter", caption}, direction = "horizontal"}
  frame.auto_center = true
  script_data.rename_frames[player.index] = frame
  player.opened = frame
  -- A synchronous GUI handler can replace the dialog or end this session.
  if not player.valid or script_data.rename_frames[player.index] ~= frame then return end
  if not frame.valid or player.opened ~= frame then return unlink_teleporter(player) end

  local textfield = frame.add{type = "textfield", text = caption, icon_selector = true}
  textfield.style.horizontally_stretchable = true
  textfield.focus()
  textfield.select_all()
  util.register_gui(script_data.button_actions, textfield, {type = "confirm_rename_textfield", textfield = textfield, flying_text = text, tag = param.tag})

  local confirm = frame.add{type = "sprite-button", sprite = "utility/enter", style = "tool_button", tooltip = {"gui.confirm"}}
  util.register_gui(script_data.button_actions, confirm, {type = "confirm_rename_button", textfield = textfield, flying_text = text, tag = param.tag})

end

local get_force_color = function(force)
  local player = force.connected_players[1]
  if player and player.valid then
    return player.chat_color
  end
  return {r = 1, b = 1, g = 1}
end

local add_recent = function(player, teleporter)
  local recent = script_data.recent[player.name]
  if not recent then
    recent = {}
    script_data.recent[player.name] = recent
  end
  recent[teleporter.unit_number] = game.tick
  if table_size(recent) >= 9 then
    local min = math.huge
    local index
    for k, tick in pairs (recent) do
      if tick < min then
        min = tick
        index = k
      end
    end
    if index then recent[index] = nil end
  end
end

unlink_teleporter = function(player)
  local index = player.index
  local source = script_data.player_linked_teleporter[index]
  script_data.player_linked_teleporter[index] = nil
  if source then
    -- Restore only the body we paused. Older saved links refer to the current body.
    local bodies = script_data.linked_characters
    local character = (bodies and bodies[index]) or player.character
    if bodies then bodies[index] = nil end
    if character and character.valid then character.disabled_by_script = false end
    if source.valid then
      source.disabled_by_script = false
      add_recent(player, source)
    end
  end
  close_gui(get_rename_frame(player))
  script_data.rename_frames[index] = nil
  close_gui(get_teleporter_frame(player))
  script_data.teleporter_frames[index] = nil
  script_data.button_actions[index] = nil
  if script_data.search_boxes then script_data.search_boxes[index] = nil end
end

local function linked_body(player, source)
  if not (source and source.valid and player.controller_type == defines.controllers.character) or player.vehicle then return end
  local body = player.character
  local bodies = script_data.linked_characters
  if not (body and body.valid and body.surface == source.surface) then return end
  if bodies and bodies[player.index] and body ~= bodies[player.index] then return end
  -- Entry snaps the character to the centre of a pad with a one-tile trigger radius.
  local pos, centre = body.position, source.position
  if (pos.x - centre.x)^2 + (pos.y - centre.y)^2 <= 1 then return body end
end

-- Only spans the synchronous teleport call; never a saved session flag.
local jumping = {}
local function changed_controller(event)
  local source = script_data.player_linked_teleporter[event.player_index]
  if not source or jumping[event.player_index] then return end
  local player = game.get_player(event.player_index)
  if player and not linked_body(player, source) then unlink_teleporter(player) end
end

local clear_teleporter_data = function(teleporter_data)
  local flying_text = teleporter_data.flying_text
  if flying_text and flying_text.valid then
    flying_text.destroy()
  end
  -- Legacy saves may still have the redundant, force-blind reverse index.
  if script_data.tag_map then script_data.tag_map = nil end
  local map_tag = teleporter_data.tag
  teleporter_data.tag = nil
  if map_tag and map_tag.valid then map_tag.destroy() end
end

-- Surface removal and silent destruction can bypass individual removal events.
-- Invalid pads no longer expose a unit or force. Detach both indexes, including
-- legacy aliases, before destroying tags that can trigger callbacks.
local function prune_invalid_teleporters()
  local retired = {}
  local function prune(index)
    for key, data in pairs(index) do
      local pad = data.teleporter
      if not (pad and pad.valid) then
        index[key] = nil
        retired[data] = true
      end
    end
  end
  for _, network in pairs(script_data.networks) do prune(network) end
  prune(script_data.teleporter_map)

  for index, source in pairs(script_data.player_linked_teleporter) do
    if not source.valid then
      local player = game.get_player(index)
      if player and player.valid then
        close_gui(get_rename_frame(player))
        script_data.rename_frames[index] = nil
        unlink_teleporter(player)
        -- An externally destroyed frame cannot deregister its children.
        script_data.button_actions[index] = nil
      end
    end
  end
  for data in pairs(retired) do clear_teleporter_data(data) end
end

local make_teleporter_gui = function(player, source)

  if not linked_body(player, source) then return unlink_teleporter(player) end
  local location, search_text, searching
  local teleporter_frame = get_teleporter_frame(player)
  if teleporter_frame then
    local box = script_data.search_boxes[player.index]
    if box and box.valid then search_text, searching = box.text, box.visible end
    location = teleporter_frame.location
    script_data.teleporter_frames[player.index] = nil
    close_gui(teleporter_frame)
    player.opened = nil
  end

  if not (source and source.valid and not script_data.to_be_removed[source.unit_number]) then
    unlink_teleporter(player)
    return
  end

  local force = source.force
  local network = script_data.networks[force.name]
  if not network then
    unlink_teleporter(player)
    return
  end

  local gui = player.gui.screen
  local frame = gui.add{type = "frame", direction = "vertical", ignored_by_interaction = false}
  if location then
    frame.location = location
  else
    frame.auto_center = true
  end

  script_data.teleporter_frames[player.index] = frame
  player.opened = frame
  if not player.valid or script_data.teleporter_frames[player.index] ~= frame then return end
  if not frame.valid or player.opened ~= frame or not linked_body(player, source) then
    return unlink_teleporter(player)
  end
  frame.ignored_by_interaction = false
  local title_flow = frame.add{type = "flow", direction = "horizontal"}
  title_flow.style.vertical_align = "center"
  local title = title_flow.add{type = "label", style = "frame_title"}
  title.drag_target = frame
  local rename_button = title_flow.add{type = "sprite-button", sprite = "utility/rename_icon", style = "mini_button_aligned_to_text_vertically_when_centered", visible = source.force == player.force}
  local pusher = title_flow.add{type = "empty-widget", direction = "horizontal", style = "draggable_space_header"}
  pusher.style.horizontally_stretchable = true
  pusher.style.vertically_stretchable = true
  pusher.drag_target = frame
  local search_box = title_flow.add{type = "textfield", visible = searching or false, text = search_text or ""}
  local needle = (search_text or ""):lower()
  local search_button = title_flow.add{type = "sprite-button", style = "frame_action_button", sprite = "utility/search", tooltip = {"gui.search-with-focus", {"search"}}}
  util.register_gui(script_data.button_actions, search_button, {type = "search_button", box = search_box})
  script_data.search_boxes[player.index] = search_box
  local inner = frame.add{type = "frame", style = "inside_deep_frame"}
  local scroll = inner.add{type = "scroll-pane", direction = "vertical"}
  scroll.style.maximal_height = (player.display_resolution.height / player.display_scale) * 0.8
  local column_count = math.max(1, math.floor(((player.display_resolution.width / player.display_scale) * 0.6) / preview_size))
  local holding_table = scroll.add{type = "table", column_count = column_count}
  util.register_gui(script_data.button_actions, search_box, {type = "search_text_changed", parent = holding_table})
  holding_table.style.horizontal_spacing = 2
  holding_table.style.vertical_spacing = 2
  local any = false

  local recent = script_data.recent[player.name] or {}

  local stale = false
  local sorted = {}
  local i = 1
  for name, teleporter in pairs (network) do
    if teleporter.teleporter and teleporter.teleporter.valid then
      sorted[i] = {name = name, folded = name:lower(), teleporter = teleporter, unit_number = teleporter.teleporter.unit_number}
      i = i + 1
    else
      stale = true
    end
  end

  table.sort(sorted, function(a, b)
    local ta, tb = recent[a.unit_number] or -1, recent[b.unit_number] or -1
    if ta ~= tb then return ta > tb end
    if a.folded ~= b.folded then return a.folded < b.folded end
    return a.name < b.name
  end)

  local chart = player.force.chart
  for _, row in ipairs(sorted) do
    local name, teleporter = row.name, row.teleporter
    local teleporter_entity = teleporter.teleporter
    if not (teleporter_entity.valid) then
      stale = true
    elseif teleporter_entity == source then
      title.caption = name
      util.register_gui(script_data.button_actions, rename_button, {type = "rename_button", caption = name})
    else
      local position = teleporter_entity.position
      local area = {{position.x - preview_size / 2, position.y - preview_size / 2}, {position.x + preview_size / 2, position.y + preview_size / 2}}
      chart(teleporter_entity.surface, area)
      local button = holding_table.add{type = "button", name = "_"..name,
        visible = needle == "" or row.folded:find(needle, 1, true) ~= nil}
      button.style.height = preview_size + 32 + 8
      button.style.width = preview_size + 8
      button.style.left_padding = 0
      button.style.right_padding = 0
      local inner_flow = button.add{type = "flow", direction = "vertical", ignored_by_interaction = true}
      inner_flow.style.vertically_stretchable = true
      inner_flow.style.horizontally_stretchable = true
      inner_flow.style.horizontal_align = "center"
      local map = inner_flow.add
      {
        type = "minimap",
        surface_index = teleporter_entity.surface.index,
        zoom = 1,
        force = teleporter_entity.force.name,
        position = position,
      }
      -- Follow a moved destination without rebuilding the list or losing search focus.
      map.entity = teleporter_entity
      map.ignored_by_interaction = true
      map.style.height = preview_size
      map.style.width = preview_size
      map.style.horizontally_stretchable = true
      map.style.vertically_stretchable = true
      local caption = name
      if recent[teleporter_entity.unit_number] then
        caption = "[img=quantity-time] "..name
      end
      local label = inner_flow.add{type = "label", caption = caption}
      label.style.horizontally_stretchable = true
      label.style.font = "default-dialog-button"
      label.style.font_color = {}
      label.style.maximal_width = preview_size
      util.register_gui(script_data.button_actions, button, {type = "teleport_button", param = teleporter})
      any = true
    end
  end
  if not any then
    holding_table.add{type = "label", caption = {"no-teleporters"}}
  end
  if stale then prune_invalid_teleporters() end
end

local refresh_teleporter_frames = function()
  local players = game.players
  for player_index, source in pairs (script_data.player_linked_teleporter) do
    local player = players[player_index]
    local frame = player and player.valid and get_teleporter_frame(player)
    if player and player.valid then
      if not frame or not linked_body(player, source) or script_data.to_be_removed[source.unit_number] then
        unlink_teleporter(player)
      elseif not get_rename_frame(player) then
        make_teleporter_gui(player, source)
      end
    end
  end
end

local check_player_linked_teleporter = function(player)
  local source = script_data.player_linked_teleporter[player.index]
  if source and source.valid then
    make_teleporter_gui(player, source)
  else
    unlink_teleporter(player)
  end
end

local function add_pad_tag(name, data)
  local pad = data.teleporter
  local adding = script_data.adding_tag
  script_data.adding_tag = true
  local tag = pad.force.add_chart_tag(pad.surface, {
    icon = {type = "item", name = teleporter_name},
    position = pad.position,
    text = name
  })
  script_data.adding_tag = adding
  local network = pad.valid and script_data.networks[pad.force.name]
  if network and network[name] == data and script_data.teleporter_map[pad.unit_number] == data and not data.tag then
    data.tag = tag
  elseif tag and tag.valid then
    tag.destroy()
  end
end

local resync_teleporter = function(name, teleporter_data)
  local teleporter = teleporter_data.teleporter
  if not (teleporter and teleporter.valid) then
    return
  end
  local force = teleporter.force
  local surface = teleporter.surface
  local color = get_force_color(force)

  clear_teleporter_data(teleporter_data)
  teleporter_data.name, teleporter_data.force_name = name, force.name
  teleporter_data.registration = script.register_on_object_destroyed(teleporter)

  local flying_text = rendering.draw_text
  {
    text = name,
    surface = surface,
    alignment = "center",
    target = {entity = teleporter, offset = {0, -2}},
    forces = {force},
    only_in_alt_mode = true,
    use_rich_text = true,
    color = color
  }
  teleporter_data.flying_text = flying_text

  add_pad_tag(name, teleporter_data)

end

local function named_teleporter(force, name)
  local network = script_data.networks[force.name]
  local data = network and network[name]
  local pad = data and data.teleporter
  if pad and pad.valid and pad.force.index == force.index and script_data.teleporter_map[pad.unit_number] == data then
    return data
  end
end

local is_name_available = function(force, name)
  local network = script_data.networks[force.name]
  return not network[name]
end

local rename_teleporter = function(force, old_name, new_name)
  if old_name == new_name then
    refresh_teleporter_frames()
    return
  end
  local network = script_data.networks[force.name]
  local teleporter_data = network[old_name]
  network[new_name] = teleporter_data
  network[old_name] = nil
  resync_teleporter(new_name, teleporter_data)
  refresh_teleporter_frames()
end

local function confirm_rename(event, param)
  local player = game.players[event.player_index]
  if not (player and player.valid) then return end
  local frame = get_rename_frame(player)
  if not (frame and param.textfield.valid and param.textfield.parent == frame) then return end
  local flying_text = param.flying_text
  local old_name = flying_text and flying_text.valid and flying_text.text
  local data = old_name and named_teleporter(player.force, old_name)
  local label = data and data.flying_text
  if not (label and label.valid and label.id == flying_text.id) then
    -- Another player can rename the pad on the map while this draft is open.
    player.print({"paranoidal-teleporter-stale-name"})
    return
  end
  local new_name = param.textfield.text

  if new_name == "" or (new_name ~= old_name and not is_name_available(player.force, new_name)) then
    player.print({"name-already-taken"})
    return
  end

  close_gui(frame)
  rename_teleporter(player.force, old_name, new_name)
end

local gui_actions =
{
  rename_button = function(event, param)
    make_rename_frame(game.get_player(event.player_index), param.caption)
  end,
  cancel_rename = function(event, param)
    local player = game.get_player(event.player_index)
    close_gui(get_rename_frame(player))
    check_player_linked_teleporter(player)
  end,
  confirm_rename_button = function(event, param)
    if event.name == defines.events.on_gui_click then confirm_rename(event, param) end
  end,
  confirm_rename_textfield = function(event, param)
    if event.name == defines.events.on_gui_confirmed then confirm_rename(event, param) end
  end,
  teleport_button = function(event, param)
    local teleport_param = param.param
    if not teleport_param then return end
    local destination = teleport_param.teleporter
    if not (destination and destination.valid) then return end
    local player = game.players[event.player_index]
    if not (player and player.valid) then return end
    local source = script_data.player_linked_teleporter[player.index]
    local body = linked_body(player, source)
    if not body then return unlink_teleporter(player) end
    if source == destination or source.force ~= destination.force
        or script_data.teleporter_map[destination.unit_number] ~= teleport_param
        or not script_data.teleporter_map[source.unit_number] then return end
    local destination_surface, destination_position = destination.surface, destination.position
    local origin_surface, origin_position = body.surface, body.position
    local fact = {
      player_index = player.index,
      force_index = player.force.index,
      source_surface_index = origin_surface.index,
      destination_surface_index = destination_surface.index,
    }
    local index = player.index
    if jumping[index] then return end
    jumping[index] = true
    local arrived = player.teleport(destination_position, destination_surface)
    jumping[index] = nil
    if not arrived then
      if player.valid then
        changed_controller(event)
        player.print({"paranoidal-teleport-failed"})
      end
      return
    end

    if destination_surface.valid then create_flash(destination_surface, destination_position) end
    if origin_surface.valid then create_flash(origin_surface, origin_position) end
    if destination.valid then destination.timeout = destination.prototype.timeout end
    if player.valid then
      if script_data.player_linked_teleporter[index] == source then unlink_teleporter(player) end
      if destination.valid then add_recent(player, destination) end
    end
    script.raise_event(jump_completed, fact)
  end,

  search_text_changed = function(event, param)
    local box = event.element
    local search = box.text:lower()
    local parent = param.parent
    for k, child in pairs (parent.children) do
      child.visible = search == "" or child.name:sub(2):lower():find(search, 1, true) ~= nil
    end
  end,
  search_button = function(event, param)
    param.box.visible = not param.box.visible
    if param.box.visible then param.box.focus() end
  end
}

local get_network = function(force)
  local name = force.name
  local network = script_data.networks[name]
  if network then return network end
  script_data.networks[name] = {}
  return script_data.networks[name]
end

local on_built_entity = function(event)
  local entity = event.created_entity or event.entity or event.destination
  if not (entity and entity.valid) then return end
  if entity.name ~= teleporter_name then return end
  local unit = entity.unit_number
  -- A second build notification must not replace the record, label or tag.
  if script_data.teleporter_map[unit] then return end
  local network = get_network(entity.force)
  local base = "Teleporter " .. unit
  local name, suffix = base, 2
  while network[name] do
    name = base .. " (" .. suffix .. ")"
    suffix = suffix + 1
  end
  local teleporter_data = {teleporter = entity}
  network[name] = teleporter_data
  script_data.teleporter_map[unit] = teleporter_data
  resync_teleporter(name, teleporter_data)
  refresh_teleporter_frames()
end

local function retire(unit, teleporter_data)
  local network = script_data.networks[teleporter_data.force_name]
  local caption = teleporter_data.name
  if network and caption and network[caption] == teleporter_data then
    network[caption] = nil
  else
    -- A lost label, stale caption or changed force must not delete another pad.
    for _, entries in pairs(script_data.networks) do
      for key, record in pairs(entries) do
        if record == teleporter_data then entries[key] = nil end
      end
    end
  end
  script_data.teleporter_map[unit] = nil
  script_data.to_be_removed[unit] = true
  clear_teleporter_data(teleporter_data)
  refresh_teleporter_frames()
  script_data.to_be_removed[unit] = nil
end

local function on_destroyed(event)
  local data = script_data.teleporter_map[event.useful_id]
  if data and data.registration == event.registration_number then retire(event.useful_id, data) end
end

local teleporter_triggered = function(entity, character)
  if not (entity and entity.valid and entity.name == teleporter_name) or entity.disabled_by_script then return end
  if character.type ~= "character" then return end
  local player = character.player
  if not player or player.controller_type ~= defines.controllers.character or player.vehicle or character.disabled_by_script
    or jumping[player.index] or script_data.player_linked_teleporter[player.index] then return end
  local network = script_data.networks[entity.force.name]
  local known = script_data.teleporter_map[entity.unit_number]
  local label = known and known.flying_text
  if not (network and label and label.valid and network[label.text] == known) then return end
  if character.surface ~= entity.surface or not player.teleport(entity.position) then return end
  if not player.valid or linked_body(player, entity) ~= character or entity.disabled_by_script
    or character.disabled_by_script or script_data.player_linked_teleporter[player.index]
    or script_data.teleporter_map[entity.unit_number] ~= known then return end
  if not known.registration then known.registration = script.register_on_object_destroyed(entity) end
  entity.disabled_by_script = true
  entity.timeout = entity.prototype.timeout
  character.disabled_by_script = true
  script_data.player_linked_teleporter[player.index] = entity
  script_data.linked_characters = script_data.linked_characters or {}
  script_data.linked_characters[player.index] = character
  make_teleporter_gui(player, entity)
end

local on_entity_removed = function(event)
  local entity = event.entity
  if not (entity and entity.valid and entity.name == teleporter_name) then return end
  local data = script_data.teleporter_map[entity.unit_number]
  if data and data.teleporter == entity then retire(entity.unit_number, data) end
end

local on_gui_action = function(event)
  local element = event.element
  if not (element and element.valid) then return end
  local player_script_data = script_data.button_actions[event.player_index]
  if not player_script_data then return end
  local action = player_script_data[element.index]
  if action then
    gui_actions[action.type](event, action)
    return true
  end
end


local on_gui_closed = function(event)
  local element = event.element
  if not element then return end

  local player = game.get_player(event.player_index)

  local rename_frame = get_rename_frame(player)
  if rename_frame and rename_frame == element then
    close_gui(rename_frame)
    check_player_linked_teleporter(player)
    return
  end

  local teleporter_frame = get_teleporter_frame(player)
  if teleporter_frame and teleporter_frame == element and not teleporter_frame.ignored_by_interaction then
    close_gui(teleporter_frame)
    unlink_teleporter(player)
    return
  end

end

local function end_session(event)
  local index = event.player_index
  local player = game.get_player(index)
  close_gui(get_rename_frame(player))
  script_data.rename_frames[index] = nil
  unlink_teleporter(player)
  -- Only permanent deletion retires the name and the reusable player index.
  if event.name == defines.events.on_pre_player_removed then
    if script_data.recent then script_data.recent[player.name] = nil end
    script_data.button_actions[index] = nil
    if script_data.linked_characters then script_data.linked_characters[index] = nil end
  end
end

local function reindex_teleporters()
  local rows, recorded = {}, {}
  for previous_force, network in pairs(script_data.networks) do
    for name, data in pairs(network) do
      local pad = data.teleporter
      if pad and pad.valid then
        local unit = pad.unit_number
        local row = {name = name, data = data, unit = unit, force = pad.force.name,
          resident = pad.force.name == previous_force}
        local other = recorded[unit]
        if not other or (row.resident and not other.resident) or (row.resident == other.resident and row.name < other.name) then
          recorded[unit] = row
        end
      else
        clear_teleporter_data(data)
      end
    end
  end
  -- A save can already contain a pad orphaned from its old name index.
  for unit, data in pairs(script_data.teleporter_map) do
    local pad = data.teleporter
    if not recorded[unit] and pad and pad.valid then
      local label = data.flying_text
      recorded[unit] = {unit = unit, data = data, force = pad.force.name,
        name = label and label.valid and label.text or "Teleporter " .. unit, resident = false}
    end
  end
  local reserved = {}
  for _, row in pairs(recorded) do
    rows[#rows + 1] = row
    reserved[row.force] = reserved[row.force] or {}
    reserved[row.force][row.name] = true
  end
  table.sort(rows, function(a, b)
    if a.resident ~= b.resident then return a.resident end
    return a.unit < b.unit
  end)

  -- Old rename buttons reference old labels, which are about to be retired.
  for index, frame in pairs(script_data.rename_frames) do
    close_gui(frame)
    script_data.rename_frames[index] = nil
  end
  script_data.networks, script_data.teleporter_map, script_data.tag_map = {}, {}, nil
  for _, row in ipairs(rows) do
    local network = get_network(row.data.teleporter.force)
    local name, suffix = row.name, 2
    if network[name] then
      repeat
        name = row.name .. " (" .. suffix .. ")"
        suffix = suffix + 1
      until not network[name] and not reserved[row.force][name]
    end
    network[name] = row.data
    script_data.teleporter_map[row.unit] = row.data
    resync_teleporter(name, row.data)
  end
  -- A legacy stale network may already have linked a player without a frame.
  for index, source in pairs(script_data.player_linked_teleporter) do
    local player = game.get_player(index)
    if player and player.valid then make_teleporter_gui(player, source) end
  end
end

-- Tag numbers are unique only within one force. A saved number or name alone is not ownership.
local function tag_owner(force, tag, name)
  if not (force and force.valid and tag and tag.valid and tag.force.index == force.index) then return end
  local data = named_teleporter(force, name)
  local owned = data and data.tag
  if owned and owned.valid and owned.force.index == force.index and owned.tag_number == tag.tag_number then
    return data
  end
end

-- A moved pad does not move its visitor or the chart tag. The label already targets the entity.
local function on_pad_moved(event)
  local pad = event.entity
  if not (pad.valid and pad.name == teleporter_name) then return end
  local data = script_data.teleporter_map[pad.unit_number]
  if not data or data.teleporter ~= pad then return end
  local old, pos = event.old_position, pad.position
  if old.x == pos.x and old.y == pos.y then return end

  for index, source in pairs(script_data.player_linked_teleporter) do
    if source == pad and not jumping[index] then
      local player = game.get_player(index)
      if player and not linked_body(player, pad) then unlink_teleporter(player) end
    end
  end

  -- Preserve the tag ID and any deliberate offset. Pads only teleport on their own surface.
  local tag = data.tag
  if not (pad.valid and tag and tag.valid and tag.surface == pad.surface
      and tag_owner(pad.force, tag, tag.text) == data) then return end
  local at = tag.position
  if at.x == old.x and at.y == old.y then tag.position = pad.position end
end

-- SignalID omits the item type when read from a chart tag.
local function is_pad_icon(icon)
  return icon and (not icon.type or icon.type == "item") and icon.name == teleporter_name
end

local on_chart_tag_modified = function(event)
  local force = event.force
  local tag = event.tag
  if not tag_owner(force, tag, event.old_text) then
    -- Editing an ordinary marker must not bypass the reserved icon check.
    -- Restore only the icon, including its quality. Never delete the player's marker.
    if event.player_index and tag.valid and tag.force == force and is_pad_icon(tag.icon)
        and not is_pad_icon(event.old_icon) and not tag_owner(force, tag, tag.text) then
      local previous = event.old_icon
      if not (previous and previous.name) then
        previous = nil
        if tag.text == "" then tag.text = event.old_text end
      end
      if tag.valid then tag.icon = previous end
      local player = game.get_player(event.player_index)
      if player and player.valid then player.print({"cant-add-tag"}) end
    end
    return
  end
  local player = event.player_index and game.get_player(event.player_index)

  local old_name = event.old_text
  local new_name = tag.text
  if not is_pad_icon(tag.icon) then
    --They're trying to modify the icon! Straight to JAIL!
    if player and player.valid then player.print({"cant-change-icon"}) end
    tag.icon = {type = "item", name = teleporter_name}
  end
  if new_name == old_name then
    return
  end
  if new_name == "" or not is_name_available(force, new_name) then
    if player and player.valid then
      player.print({"name-already-taken"})
    end
    tag.text = old_name
    return
  end
  rename_teleporter(force, old_name, new_name)
end

local on_chart_tag_removed = function(event)
  local force = event.force
  local tag = event.tag
  if not (tag and tag.valid) then return end
  local name = tag.text
  local teleporter_data = tag_owner(force, tag, name)
  if not teleporter_data then return end
  -- Keep the render ID held by an open rename dialog; only the tag is going away.
  teleporter_data.tag = nil
  add_pad_tag(name, teleporter_data)
end

local on_chart_tag_added = function(event)
  -- Other scripts can project arbitrary item signals onto their own markers.
  if not event.player_index or script_data.adding_tag then return end
  local tag = event.tag
  if tag and tag.valid and is_pad_icon(tag.icon) then
    local player = game.get_player(event.player_index)
    if player and player.valid then player.print({"cant-add-tag"}) end
    tag.destroy()
    return
  end
end

local toggle_search = function(player)
  local box = script_data.search_boxes[player.index]
  if not (box and box.valid) then return end
  box.visible = true
  box.focus()
end

local on_search_focused = function(event)
  local player = game.get_player(event.player_index)
  toggle_search(player)
end

local function on_display_changed(event)
  local player = game.get_player(event.player_index)
  -- The rename dialog auto-centres. Closing it here discards the draft and
  -- its close handler would rebuild the destination list a second time.
  if not get_rename_frame(player) then check_player_linked_teleporter(player) end
end

local on_trigger_created_entity = function(event)
  local entity = event.entity
  if not (entity and entity.valid) then return end
  if entity.name ~= teleporter_sticker then return end
  local source = event.source
  if not (source and source.valid) then return end
  local stuck_to = entity.sticked_to
  if not (stuck_to and stuck_to.valid) then return end
  teleporter_triggered(source, stuck_to)
end

local teleporters = {}

teleporters.events =
{
  [defines.events.on_built_entity] = on_built_entity,
  [defines.events.on_robot_built_entity] = on_built_entity,
  [defines.events.script_raised_built] = on_built_entity,
  [defines.events.script_raised_revive] = on_built_entity,
  [defines.events.on_entity_cloned] = on_built_entity,
  [defines.events.on_space_platform_built_entity] = on_built_entity,
  [defines.events.script_raised_teleported] = on_pad_moved,

  [defines.events.on_object_destroyed] = on_destroyed,
  [defines.events.on_entity_died] = on_entity_removed,
  [defines.events.on_player_mined_entity] = on_entity_removed,
  [defines.events.on_robot_mined_entity] = on_entity_removed,
  [defines.events.script_raised_destroy] = on_entity_removed,
  [defines.events.on_space_platform_mined_entity] = on_entity_removed,

  [defines.events.on_gui_click] = on_gui_action,
  [defines.events.on_gui_text_changed] = on_gui_action,
  [defines.events.on_gui_confirmed] = on_gui_action,
  [defines.events.on_gui_closed] = on_gui_closed,
  [require("shared").hotkeys.focus_search] = on_search_focused,
  [defines.events.on_player_display_resolution_changed] = on_display_changed,
  [defines.events.on_player_display_scale_changed] = on_display_changed,

  [defines.events.on_player_died] = end_session,
  [defines.events.on_player_left_game] = end_session,
  [defines.events.on_player_changed_force] = end_session,
  [defines.events.on_player_changed_surface] = changed_controller,
  [defines.events.on_player_changed_position] = changed_controller,
  [defines.events.on_player_controller_changed] = changed_controller,
  [defines.events.on_player_driving_changed_state] = changed_controller,
  [defines.events.on_pre_player_removed] = end_session,
  [defines.events.on_forces_merged] = reindex_teleporters,
  [defines.events.on_surface_deleted] = prune_invalid_teleporters,
  [defines.events.on_surface_cleared] = prune_invalid_teleporters,

  [defines.events.on_chart_tag_modified] = on_chart_tag_modified,
  [defines.events.on_chart_tag_removed] = on_chart_tag_removed,
  [defines.events.on_chart_tag_added] = on_chart_tag_added,

  [defines.events.on_trigger_created_entity] = on_trigger_created_entity
}

-- core/event_handler registers its dispatcher before these lifecycle callbacks.
local function filter_pad_events()
  local filters = {{filter = "name", name = teleporter_name}}
  script.set_event_filter(defines.events.on_entity_died, filters)
  script.set_event_filter(defines.events.script_raised_teleported, filters)
end

teleporters.on_init = function()
  storage.teleporters = storage.teleporters or script_data
  filter_pad_events()
end

teleporters.on_load = function()
  script_data = storage.teleporters
  filter_pad_events()
end

teleporters.on_configuration_changed = reindex_teleporters

return teleporters
