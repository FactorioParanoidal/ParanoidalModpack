local names = require("generator")
local events = defines.events
local function inner_type(entity)
  return entity.type == "entity-ghost" and entity.ghost_type or entity.type
end

local function assign(entity, name)
  if name then
    entity.backer_name = name
    storage.used[name] = true
  end
end

-- Respect the name supplied by a blueprint, undo or MU replacement. Robots
-- revive a named ghost without a second roll.
local function auto_name(entity, scripted)
  if not (entity and entity.valid) then return end
  local kind = inner_type(entity)
  if not names.supported[kind] then return end
  if entity.type == "entity-ghost" then
    if entity.backer_name ~= "" then return end
  elseif scripted and settings.global["runames-set-backer"].value then return
  elseif not names.is_backer(entity.backer_name) then return end
  assign(entity, names.pick(kind))
end
local built, scripted = {}, {}
for _, kind in ipairs(names.types) do
  built[#built + 1] = {filter = "type", type = kind}
  built[#built + 1] = {filter = "ghost_type", type = kind}
  scripted[#scripted + 1] = {filter = "type", type = kind}
end
script.on_event(events.on_built_entity, function(event) auto_name(event.entity, false) end, built)
script.on_event(events.script_raised_built, function(event)
  if event.mod_name == "MultipleUnitTrainControl-reforged" and event.mutc_name_restored == true then return end
  auto_name(event.entity, true)
end, scripted)
script.on_event(events.on_runtime_mod_setting_changed, function(event)
  if event.setting:sub(1, 12) == "runames-set-" then names.reset() end
end)

-- Remote view is allowed on the viewed surface. The selected object is not
-- itself proof of ownership and can change force while a dialog is open.
local function editable(player, entity)
  if not (player and player.valid and entity and entity.valid and player.force == entity.force
    and player.surface == entity.surface and player.controller_type ~= defines.controllers.spectator
    and names.supported[inner_type(entity)] and entity.supports_backer_name()) then return false end
  local group = player.permission_group
  if group then
    local actions = defines.input_action
    if actions.gui_text_changed and not group.allows_action(actions.gui_text_changed) then return false end
    if inner_type(entity) == "train-stop" and actions.change_train_stop_station
      and not group.allows_action(actions.change_train_stop_station) then return false end
  end
  return true
end
local function random_name(player, entity)
  local result = names.pick(inner_type(entity))
  if not result then player.print({"runames-gui.no-sets"}) end
  return result
end
script.on_event("runames-random-name", function(event)
  local player = game.get_player(event.player_index)
  local entity = player and player.selected
  if editable(player, entity) then assign(entity, random_name(player, entity)) end
end)

local function own_frame(player)
  local frame = player and player.gui.screen.runames_frame
  if frame and frame.valid and frame.get_mod() == script.mod_name then return frame end
end
local function input(frame)
  local row = frame and frame.runames_content_flow
  return row and row.runames_textfield
end
local function release(index)
  local state = storage.dialogs[index]
  if state then
    local editors = storage.watchers[state.registration]
    if editors then
      editors[index] = nil
      if not next(editors) then storage.watchers[state.registration] = nil end
    end
    storage.dialogs[index] = nil
  end
  storage.renamer[index] = nil
end
local function close(index)
  release(index)
  local player = game.get_player(index)
  local frame = own_frame(player)
  if frame then frame.destroy() end
end
local function watch(index, entity)
  local id = script.register_on_object_destroyed(entity)
  local editors = storage.watchers[id] or {}
  editors[index], storage.watchers[id] = true, editors
  storage.renamer[index] = entity
  storage.dialogs[index] = {registration = id, original = entity.backer_name}
end
local function initialize()
  names.reset()
  storage.used = storage.used or {}
  storage.renamer = storage.renamer or {}
  storage.dialogs, storage.watchers = {}, {}
  -- Retain valid saved rename fields, including old dialogs whose opened
  -- element was the text field. Do not silently commit a stale edit.
  for index, entity in pairs(storage.renamer) do
    local player = game.get_player(index)
    if editable(player, entity) and input(own_frame(player)) then watch(index, entity) else close(index) end
  end
end
script.on_init(initialize)
script.on_configuration_changed(initialize)
script.on_event(events.on_object_destroyed, function(event)
  local editors = storage.watchers[event.registration_number]
  if not editors then return end
  storage.watchers[event.registration_number] = nil
  for index in pairs(editors) do close(index) end
end)
script.on_event({events.on_player_changed_force, events.on_player_changed_surface, events.on_player_left_game}, function(event)
  if storage.renamer[event.player_index] then close(event.player_index) end
end)
script.on_event(events.on_player_removed, function(event) release(event.player_index) end)

local function focus(field, text)
  if text then field.text = text end
  field.select_all()
  field.focus()
end
local function open(player, target)
  local screen = player.gui.screen
  local previous = own_frame(player)
  if screen.runames_frame and not previous then return end
  if player.opened_gui_type == defines.gui_type.custom then
    local current = player.opened
    if not previous or (current ~= previous and current ~= input(previous)) then return end
  end
  close(player.index)
  if not editable(player, target) then return end
  local frame = screen.add{type = "frame", name = "runames_frame", direction = "vertical"}
  frame.style.bottom_padding = 4
  local title = frame.add{type = "flow", name = "runames_titlebar_flow", style = "runames_titlebar_flow"}
  local label = title.add{type = "label", style = "frame_title", caption = {"runames-gui.title"}}
  label.drag_target = frame
  local filler = title.add{type = "empty-widget", style = "draggable_space_header"}
  filler.style.horizontally_stretchable, filler.style.natural_height = true, 24
  filler.style.right_margin, filler.style.left_margin = 7, 7
  filler.drag_target = frame
  title.add{type = "sprite-button", name = "runames_cancel", sprite = "utility/close",
    style = "frame_action_button", tooltip = {"runames-gui.cancel"}}
  local row = frame.add{type = "flow", name = "runames_content_flow"}
  row.style.vertical_align = "center"
  local function button(action, sprite, style)
    local element = row.add{type = "sprite-button", name = "runames_" .. action, sprite = "utility/" .. sprite,
      style = style or "tool_button", tooltip = {"runames-gui." .. action}}
    element.style.top_margin = 1
  end
  button("random", "shuffle")
  button("reset", "refresh")
  local field = row.add{type = "textfield", name = "runames_textfield", style = "stretchable_textfield",
    icon_selector = true, text = target.backer_name}
  button("commit", "enter", "item_and_count_select_confirm")
  watch(player.index, target)
  frame.force_auto_center()
  player.opened = frame
  -- Opening the frame can synchronously hand focus to another window.
  if not (player.valid and frame.valid and own_frame(player) == frame) then return end
  if player.opened ~= frame or not field.valid or not editable(player, target) then close(player.index); return end
  focus(field)
end
script.on_event("runames-rename", function(event)
  local player = game.get_player(event.player_index)
  if player then open(player, player.selected) end
end)

local function handle(event)
  local element = event.element
  if not (element and element.valid and element.name:sub(1, 8) == "runames_" and element.get_mod() == script.mod_name) then return end
  local index, action = event.player_index, element.name
  local player = game.get_player(index)
  local frame = own_frame(player)
  if not frame then return end
  local field = input(frame)
  if event.name == events.on_gui_closed then
    if element == frame or element == field then close(index) end
    return
  end
  if action == "runames_cancel" and element.parent == frame.runames_titlebar_flow then close(index); return end
  if not field or element.parent ~= field.parent then return end
  if event.name == events.on_gui_confirmed then
    if element ~= field then return end
    action = "runames_commit"
  elseif action ~= "runames_commit" and action ~= "runames_random" and action ~= "runames_reset" then return end
  local state, target = storage.dialogs[index], storage.renamer[index]
  if not state or not editable(player, target) then close(index); return end
  if action == "runames_reset" then
    state.original, state.preview = target.backer_name, nil
    focus(field, state.original)
  elseif action == "runames_random" then
    local name = random_name(player, target)
    if name then state.preview = name; focus(field, name) end
  elseif target.backer_name ~= state.original and target.backer_name ~= field.text then
    -- Keep the draft and require an explicit second confirmation, or reset.
    state.original = target.backer_name
    player.print({"runames-gui.changed", state.original})
    field.focus()
  else
    local text = field.text
    if state.preview == text then assign(target, text) else target.backer_name = text end
    -- on_entity_renamed can close this dialog and open a different one.
    if storage.dialogs[index] == state then close(index) end
  end
end
script.on_event({events.on_gui_confirmed, events.on_gui_closed, events.on_gui_click}, handle)
