local mod_gui = require("mod-gui")
local V = require("runtime.vectors")
local R = require("runtime.research")
local A = require("runtime.actions")
local G = require("runtime.grid")
local E = {}
local editor, panel, toggle = "bob_inserter_gui", "bob_logistics_inserter_gui", "bob_logistics_inserter_button"
local function owned(element)
  return element and element.valid and element.get_mod() == script.mod_name
end
local function remove(element)
  if owned(element) then element.destroy() end
end
local function sessions() return storage.bobmods.inserters end
local function preferences(index) return storage.bobmods.logistics[index] end
local function active_sessions()
  local players = sessions()
  if not players.active_editors then
    local active = {}
    for i, session in pairs(players) do
      if type(i) == "number" and session.gui then active[i] = true end
    end
    players.active_editors = active
  end
  return players.active_editors
end
local subscribed = false
local check_open
function E.subscribe()
  local players = storage.bobmods and storage.bobmods.inserters
  local active = players and players.active_editors
  local wanted = not active or next(active) ~= nil
  if subscribed ~= wanted then
    subscribed = wanted
    script.on_nth_tick(20, wanted and check_open or nil)
  end
end
function E.close(index)
  local players = sessions()
  local session = players[index]
  local gui = session and session.gui
  if session then
    session.gui, session.entity, session.position, session.selected_buttons = nil, nil, nil, nil
    session.pickup, session.drop, session.offset = nil, nil, nil
  end
  if players.active_editors then players.active_editors[index] = nil end
  remove(gui)
  E.subscribe()
end
local function current(player, session)
  return player and player.valid and session and owned(session.gui)
    and player.opened == (session.position == "left" and session.entity or session.gui)
    and A.access(player, session.entity)
end
check_open = function()
  -- Paste, blueprint overlays and another player's shortcuts can all change
  -- the arm without a GUI event for this viewer. Reuse the open-session check.
  local redraw
  for index in pairs(active_sessions()) do
    local player, session = game.get_player(index), sessions()[index]
    local shape = current(player, session)
    if not shape then E.close(index)
    elseif not G.refresh(session, shape) then
      redraw = redraw or {}
      redraw[#redraw+1] = {player = player, gui = session.gui}
    end
  end
  -- Reopening removes and re-adds an index: never do that during traversal.
  if redraw then
    for _, row in ipairs(redraw) do
      local player = row.player
      local session = player.valid and sessions()[player.index]
      if session and session.gui == row.gui then E.reopen(player) end
    end
  end
  E.subscribe()
end
local function title(gui, caption)
  local flow = gui.add{type = "flow", name = "title_flow"}
  local label = flow.add{type = "label", name = "title", style = "frame_title", caption = caption}
  local grip = flow.add{type = "empty-widget", name = "filler", style = "bob_draggable_header"}
  label.drag_target, grip.drag_target = gui, gui
  flow.add{type = "sprite-button", name = "bob_inserter_gui_close", style = "frame_action_button", sprite = "utility/close"}
end
local function standalone(gui, entity, proto, preview, caption)
  local left = preview == "left"
  title(gui, left and {"gui.bob-inserter-gui"} or caption)
  if preview == "off" then return gui end
  local target, holder, width = gui, gui, 400
  if left then
    target = gui.add{type = "flow", name = "main_flow", style = "horizontal_flow"}
    target.style.horizontal_spacing = 12
    holder = target.add{type = "table", name = "entity_flow", style = "bob_table", column_count = 1}
    holder.add{type = "label", name = "entity_name", style = "heading_2_label", caption = proto.localised_name}
    width = 148
  end
  local frame = holder.add{type = "frame", name = "entity_frame", style = "inside_shallow_frame"}
  frame.style.width, frame.style.height, frame.style.horizontally_stretchable = width, 148, false
  local image = frame.add{type = "entity-preview", name = "entity_preview", style = "entity_button_base"}
  image.style.width, image.style.height = width, 148
  image.entity = entity
  return target
end
function E.open(player, entity, position)
  local index = player.index
  E.close(index)
  local shape = A.access(player, entity)
  if not shape then return end
  local options = settings.get_player_settings(player)
  local dock = options["bobmods-inserters-gui-position"].value
  local relative = position == "left"
  if relative and dock == "off" then return end
  local parent = relative and player.gui.relative or player.gui.screen
  remove(parent[editor])
  if parent[editor] then return end -- foreign element with the same name
  local proto = entity.type == "entity-ghost" and entity.ghost_prototype or entity.prototype
  local caption = {"gui.bob-named-inserter-gui", proto.localised_name}
  local gui = parent.add{type = "frame", name = editor, direction = "vertical"}
  local target = gui
  if relative then
    gui.caption = caption
    gui.anchor = {gui = defines.relative_gui_type.inserter_gui, position = defines.relative_gui_position[dock]}
  else
    target = standalone(gui, entity, proto, options["bobmods-inserters-show-window"].value, caption)
    gui.auto_center = true
  end
  local session = sessions()[index]
  local d, o = V.drop(entity, shape)
  session.pickup, session.drop, session.offset, session.selected_buttons =
    G.draw(target, editor, V.pickup(entity, shape), d, o, R.read(entity.force))
  gui.style.bottom_padding = 8
  gui.style.vertically_stretchable, gui.style.horizontally_stretchable = false, false
  session.gui, session.entity, session.position = gui, entity, position
  active_sessions()[index] = true
  E.subscribe()
  if not relative then player.opened = gui end
end
function E.refresh(player, entity)
  if not (player and player.valid and entity and entity.valid) then return end
  local session = sessions()[player.index]
  local shape = session and session.entity == entity and current(player, session)
  if shape and not G.refresh(session, shape) then E.reopen(player) end
end
function E.reopen(player)
  local session = sessions()[player.index]
  if not (session and session.gui) then return end
  if not current(player, session) then E.close(player.index); return end
  local location = session.position == "center" and session.gui.location
  E.open(player, session.entity, session.position)
  if location and owned(session.gui) then session.gui.location = location end
end

local fields = {bob_logistics_inserter_enabled = "enabled", bob_logistics_inserter_enabled2 = "enabled2",
  bob_logistics_inserter_long_in = "long_in", bob_logistics_inserter_long_out = "long_out", bob_logistics_inserter_near = "near"}
local function visible(player)
  return not script.active_mods.GUI_Unifyer and settings.get_player_settings(player)["bobmods-inserters-button-enable"].value
end
function E.panel(player)
  local left, preset = player.gui.left, preferences(player.index)
  remove(left[panel])
  if left[panel] or not (preset and preset.show and visible(player)) then return end
  local t = R.read(player.force)
  local frame = left.add{type = "frame", name = panel, direction = "vertical"}
  frame.style.bottom_padding = 8
  frame.style.vertically_stretchable, frame.style.horizontally_stretchable = false, false
  local table_gui = frame.add{type = "table", name = "table", column_count = 1, style = "bob_table"}
  local function option(key, caption)
    table_gui.add{type = "checkbox", name = "bob_logistics_inserter_" .. key, state = preset[key] == true,
      caption = {"gui.bob-logistics-" .. caption}}
  end
  if t.long or t.near then option("enabled", "enabled") end
  if preset.enabled then
    if t.long then
      option("long_in", t.more and "pickup" or "long")
      if t.more then option("long_out", "drop") end
    end
    if t.near then option("near", "near") end
  end
  option("enabled2", "enabled2")
  if preset.enabled2 then
    G.draw(frame, "bob_logistics", V.tiles[preset.pickup], V.tiles[preset.drop], V.offsets[preset.offset], t)
  end
end
function E.setup(player)
  local gui = player.gui
  remove(gui.center[editor])
  remove(gui.top[panel])
  remove(gui.top[toggle])
  local frame = gui.top.mod_gui_top_frame
  local flow = gui.top.mod_gui_button_flow or (frame and frame.mod_gui_inner_frame)
  if visible(player) then
    flow = mod_gui.get_button_flow(player)
    if not flow[toggle] then
      flow.add{type = "sprite-button", name = toggle, tooltip = {"gui.bob-inserter-open-gui"},
        sprite = "item/fast-inserter", style = "mod_gui_button"}
    end
  elseif flow then remove(flow[toggle]) end -- never destroy a shared mod-gui parent
  E.panel(player)
end
local function preset_click(player, parent, id, field, checked)
  local frame = player.gui.left[panel]
  if not owned(frame) then return end
  local preset = preferences(player.index)
  if not (preset and preset.show) then return end
  if field then
    if parent ~= frame.table then return end
    preset[field] = checked
    if field == "enabled" or field == "enabled2" then
      if checked then preset[field == "enabled" and "enabled2" or "enabled"] = false end
      E.panel(player)
    end
    return
  end
  local grid = frame.main_table
  if not (grid and preset.enabled2) then return end
  local drop = grid.drop.table
  local key
  if parent == grid.pickup.bob_logistics_pickup then key = "pickup"
  elseif parent == drop.bob_logistics_drop then key = "drop"
  elseif drop.offset and parent == drop.offset.bob_logistics_offset and V.offsets[id] then key = "offset" end
  if key then
    G.select(parent, preset[key], id)
    preset[key] = id
  end
end
local events = defines.events
script.on_event(events.on_gui_checked_state_changed, function(event)
  local button = event.element
  if not (button and button.valid) then return end
  local name = button.name
  local id, field = G.ids[name], fields[name]
  if not (id or field) or not owned(button) then return end
  local index = event.player_index
  local player, session, parent = game.get_player(index), sessions()[index], button.parent
  if not (player and parent) then return end
  local kind = id and session and (parent == session.pickup and "pickup" or parent == session.drop and "drop"
    or parent == session.offset and "offset")
  if not kind then return preset_click(player, parent, id, field, button.state) end
  local shape = current(player, session)
  if not shape then E.close(index); return end
  local entity, gui = session.entity, session.gui
  if not A.cell(player, entity, shape, kind, id) then E.reopen(player); return end
  -- A position event can destroy or replace either the entity or the editor.
  if not (button.valid and gui.valid and session.gui == gui) then return end
  shape = current(player, session)
  if not shape then E.close(index); return end
  if not G.refresh(session, shape) then E.reopen(player); return end
  local checked = session.selected_buttons[kind] == id
  if button.state ~= checked then button.state = checked end
end)
script.on_event(events.on_gui_click, function(event)
  local button = event.element
  if not (button and button.valid) then return end
  local name, index = button.name, event.player_index
  if name == "bob_inserter_gui_close" and owned(button) then
    local session, parent = sessions()[index], button.parent
    if session and session.gui and parent and parent.parent == session.gui then E.close(index) end
  elseif name == toggle and owned(button) then
    local player, preset = game.get_player(index), preferences(index)
    if player and preset and visible(player) and mod_gui.get_button_flow(player)[toggle] == button then
      preset.show = not preset.show
      E.panel(player)
    end
  end
end)
script.on_event(events.on_gui_closed, function(event)
  local session = sessions()[event.player_index]
  if not (session and session.gui) then return end
  if (session.position == "center" and event.gui_type == defines.gui_type.custom and session.gui == event.element)
    or (session.position == "left" and event.gui_type == defines.gui_type.entity and session.entity == event.entity) then
    E.close(event.player_index)
  end
end)
script.on_event(events.on_gui_opened, function(event)
  if event.gui_type ~= defines.gui_type.entity then return end
  local player = game.get_player(event.player_index)
  if player and V.name(event.entity) then E.open(player, event.entity, "left") else E.close(event.player_index) end
end)
script.on_event(events.on_runtime_mod_setting_changed, function(event)
  if not event.player_index then return end
  local name = event.setting
  if name ~= "bobmods-inserters-button-enable" and name ~= "bobmods-inserters-gui-position"
    and name ~= "bobmods-inserters-show-window" then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local session = sessions()[player.index]
  if name == "bobmods-inserters-button-enable" then E.setup(player)
  elseif name == "bobmods-inserters-gui-position" then
    if session and session.position == "left" then E.reopen(player)
    elseif player.opened_gui_type == defines.gui_type.entity and V.name(player.opened) then E.open(player, player.opened, "left") end
  elseif session and session.position == "center" then E.reopen(player) end
end)
return E
