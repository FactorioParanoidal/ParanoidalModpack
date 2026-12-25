local players = {}
local shortcut = minime.toggle_gui_input_shortcut_name
local armor_id = defines.inventory.character_armor
local function valid(object) return object and object.valid end

local function set_shortcut(player, value)
  if prototypes.shortcut[shortcut] and player.is_shortcut_available(shortcut) ~= value then
    player.set_shortcut_available(shortcut, value)
  end
end

local function shortcut_events(enabled)
  if not enabled then
    if not mod.optional_events.shortcut then return end
    if minime.character_selector then
      for _, record in pairs(mod.player_data) do
        if record.settings and record.settings.toggle_gui_with == "shortcut" then return end
      end
    end
    minime_events.detach_events(minime.optional_events.shortcut)
    mod.optional_events.shortcut = nil
  elseif not mod.optional_events.shortcut then
    minime_events.attach_events(minime.optional_events.shortcut)
    mod.optional_events.shortcut = true
  end
end

function players.update_global_settings(setting, options)
  if type(setting) == "table" then options, setting = setting, nil end
  local name = "minime_show-character-removal-buttons"
  if setting and setting ~= name then return end
  local value = minime.get_global_setting(name)
  if mod.map_settings.show_removal_buttons == value then return end
  mod.map_settings.show_removal_buttons = value
  if minime.character_selector and not (options and options.keep_gui) then
    for _, player in pairs(game.connected_players) do
      if mod.player_data[player.index] then minime_gui.selector.init_gui(player) end
    end
  end
end

local function update_settings(player, data, setting)
  local config = settings.get_player_settings(player)
  local current = data.settings or {}
  data.settings = current
  if not setting or setting == "minime_toggle-gui-with" then
    current.toggle_gui_with = config["minime_toggle-gui-with"].value
    local enabled = minime.character_selector and current.toggle_gui_with == "shortcut" or false
    set_shortcut(player, enabled)
    shortcut_events(enabled)
    if setting then
      if not minime.character_selector or enabled or data.suspended then minime_gui.selector.remove_toggle_button(player)
      else minime_gui.selector.create_toggle_button(player) end
    end
  end
  if not setting or setting == "minime_close-gui-on-selection" then
    current.close_gui_on_selection = config["minime_close-gui-on-selection"].value
  end
  if not setting or setting == "minime_followmode" then
    current.character_follows_player = config.minime_followmode.value == "character_follows_player"
  end
end

function players.on_runtime_mod_setting_changed(event)
  local setting = event.setting
  if not minime.prefixed(setting, minime.mod_settings_prefix) then return end
  if event.setting_type == "runtime-global" then return players.update_global_settings(setting) end
  local player = event.player_index and game.get_player(event.player_index)
  if not player or not player.connected then return end
  local data = mod.player_data[player.index]
  if data then update_settings(player, data, setting)
  elseif not player.cutscene_character then players.init_player(event) end
end

local function toggle(event, name)
  if name ~= shortcut or not minime.character_selector then return end
  local data = mod.player_data[event.player_index]
  if data and not data.suspended then minime_gui.selector.gui_toggle(event.player_index) end
end
function players.on_lua_shortcut(event) toggle(event, event.prototype_name) end
function players.on_custom_input(event) toggle(event, event.input_name) end

local function armor(body)
  local inv = valid(body) and body.get_inventory(armor_id)
  return inv and #inv > 0 and inv[1] or nil
end

local function update_preview_armor(preview, source)
  local dest = armor(preview)
  if not dest then return end
  if source and source.valid_for_read then
    if not dest.valid_for_read or dest.name ~= source.name or dest.quality ~= source.quality then
      -- Preview animations depend on the armor, not on the player's equipment
      -- or item identity. Never duplicate a live grid onto a preview surface.
      dest.set_stack{name = source.name, quality = source.quality, count = 1}
    end
  elseif dest.valid_for_read then dest.clear() end
end

local function make_preview(name, player, data, source)
  local entry = mod.minime_characters[name]
  if not (entry and data.available_characters[name]) then return end
  local rooms = minime_surfaces.preview_rooms
  if not entry.preview or entry.preview ~= rooms.current(name) then
    minime_character.initialize_character_preview(name)
  end
  local pos = {(player.index - 1) * 10, 0}
  local preview = rooms.entity(name, player, pos)
  if not preview then return end
  update_preview_armor(preview, source)
  if data.show_character_list and not data.suspended and data.gui_character_pages_lookup and
      data.gui_character_pages_lookup[name] == data.character_gui_page then preview.disabled_by_script = false end
end

function players.initialize_player_previews(value, options)
  if not minime.character_selector then return end
  local player = minime.ascertain_player(value)
  if not player or not player.connected then return end
  local data = mod.player_data[player.index]
  if not data then return end
  if not data.available_characters then minime_gui.available.init_player_character_list(player) end
  local source = armor(player.character or data.detached_character or data.dummy)
  local name = options and options.character
  if name then
    make_preview(name, player, data, source)
    minime_gui.selector.preview_changed(player, name)
  else
    for skin, enabled in pairs(data.available_characters) do
      if enabled then make_preview(skin, player, data, source) end
    end
  end
end

function players.remove_single_character_preview(value, name)
  local player = minime.ascertain_player(value)
  if not player then return end
  local rooms = minime_surfaces.preview_rooms
  local room = rooms.current(name)
  if not room then return end
  rooms.remove_one(name, player.index)
  if not next(room.entities) and minime_surfaces.delete_surface(room.surface, name) then
    local entry = mod.minime_characters[name]
    if entry then entry.preview = nil end
  end
end

-- Only the GUI, never the character or the handcraft queue, is affected by
-- changing a list of visible skins or by a remote registration.
function players.refresh_selector(player, focus)
  local data = mod.player_data[player.index]
  if not data or not player.connected then return end
  if not minime.character_selector then return minime_gui.remove_gui(player) end
  minime_gui.make_gui_character_pages(player)
  if focus then data.character_gui_page = minime_gui.selector.get_character_gui_page(player) end
  players.initialize_player_previews(player)
  minime_gui.init_guis(player)
  if data.suspended then minime_gui.disable_guis(player) end
end

local function bonus(stack)
  if stack and stack.valid_for_read then return stack.prototype.get_inventory_size_bonus(stack.quality) or 0 end
  return 0
end

function players.update_armor(event)
  local index = event.player_index
  local data = mod.player_data and mod.player_data[index]
  local player = data and game.get_player(index)
  if not player or data.suspended then return end
  local body = player.character
  if not valid(body) or minime_character.is_writing(body) then return end
  local source = armor(body)
  if minime.character_selector and data.available_characters then
    local rooms = minime_surfaces.preview_rooms
    for name, enabled in pairs(data.available_characters) do
      if enabled and (not event.character or event.character == name) then
        local preview = rooms.get(name, index)
        if preview then update_preview_armor(preview, source)
        else make_preview(name, player, data, source) end
      end
    end
  end
  if event.character then return end
  if not valid(data.dummy) then data.dummy = players.make_dummy(player, true); return end
  local previous = armor(data.dummy)
  if bonus(source) ~= bonus(previous) then
    minime_character.copy_character(body, data.dummy)
  elseif previous then
    if source and source.valid_for_read then previous.set_stack(source)
    elseif previous.valid_for_read then previous.clear() end
  end
end

function players.update_gun_inventory(event)
  local player = game.get_player(event.player_index)
  if player and valid(player.character) and not minime_character.is_writing(player.character) then
    players.backup_player(event)
  end
end

function players.update_character_color(event)
  local body = event.entity
  if not valid(body) or body.type ~= "character" or not body.player then return end
  local index, color = body.player.index, body.color
  local data = mod.player_data and mod.player_data[index]
  if not data or data.suspended then return end
  if data.char_properties then data.char_properties.color = color end
  if not minime.character_selector then return end
  for name, enabled in pairs(data.available_characters or minime.EMPTY_TAB) do
    if enabled then
      local preview = minime_surfaces.preview_rooms.get(name, index)
      if preview and not minime.compare_colors(preview.color, color) then preview.color = color end
    end
  end
end

function players.update_logistic_slots(event) minime_character.update_logistic_slots(event) end

local function owned_dummy(body, index, record)
  if not valid(body) or body.type ~= "character" or body.player or body.associated_player or
      body == record.detached_character or body == record.char_entity then return false end
  for other, value in pairs(mod.player_data) do
    if other ~= index and (value.dummy == body or value.detached_character == body or value.char_entity == body) then
      return false
    end
  end
  return true
end

function players.make_dummy(value, snapshot_if_missing)
  local player = minime.ascertain_player(value)
  if not player then minime.arg_err(value, "игрок") end
  local index = player.index
  local data = mod.player_data[index]
  local old = data.dummy
  local source = valid(old) and old or (snapshot_if_missing and player.character or nil)
  local snapshot_only
  if source then
    assert(source.type == "character", "Unexpected dummy source")
    assert(not source.player or source.player == player, "Dummy belongs to another player")
    assert(not source.associated_player or source.associated_player == player, "Dummy is associated with another player")
    snapshot_only = source == player.character or source == data.detached_character or source == data.char_entity or
      source.player or source.associated_player
    if not snapshot_only then
      assert(owned_dummy(source, index, data), "Shared dummy source")
      if source.name == minime.dummy_character_name then return source end
    end
  end
  local surface = minime_surfaces.dummy()
  local dummy = assert(surface.create_entity{name = minime.dummy_character_name, force = player.force,
    position = {index * 3, 0}}, "Cannot create replacement dummy")
  dummy.disabled_by_script = true
  if not source then return dummy end
  local exchanged = {}
  local ok, err = pcall(function()
    local mode = snapshot_only and "snapshot" or "replace"
    assert(minime_character.copy_character(source, dummy, {dummy_migration = mode}), "Cannot copy dummy")
    if not snapshot_only then
      for _, name in ipairs(minime.inventory_list) do
        local id = defines.inventory["character_"..name]
        local from, to = source.get_inventory(id), dummy.get_inventory(id)
        for i = 1, from and #from or 0 do
          local stack = from[i]
          if stack.valid_for_read and stack.item_number then
            local copy = to[i]
            assert(stack.swap_stack(copy), "Cannot retain numbered dummy item")
            exchanged[#exchanged + 1] = {stack, copy}
          end
        end
      end
      assert(source.destroy(), "Cannot retire old dummy")
    end
  end)
  if not ok then
    for i = #exchanged, 1, -1 do
      local pair = exchanged[i]
      assert(pair[1].swap_stack(pair[2]), "Cannot restore original dummy item")
    end
    if dummy.valid then dummy.destroy() end
    error(err, 0)
  end
  return dummy
end

function players.init_player(event)
  local player = minime.ascertain_player(event.player or event.player_index)
  if not player or mod.no_characters or mod.minime_uninstalled then return end
  if not player.connected then return minime_gui.remove_gui(player) end
  if player.cutscene_character then return end
  local index = player.index
  local data = mod.player_data[index] or {}
  mod.player_data[index] = data
  -- A join or configuration change need not be accompanied by a force
  -- event. Never use a sandbox controller as the player's real snapshot.
  if minime_forces.reconcile_suspension(player, data) then
    update_settings(player, data)
    if minime.character_selector then minime_gui.disable_guis(player) end
    return
  end
  local body = player.character
  if not valid(data.dummy) or data.dummy.name ~= minime.dummy_character_name or data.dummy.player or
      data.dummy.associated_player or data.dummy == data.detached_character or data.dummy == body then
    data.dummy = players.make_dummy(player)
  end
  update_settings(player, data)
  minime_character.initialize_properties(player, data)
  local controller = player.controller_type
  if not body and minime.SE_remote_view(player) then
    local detached = minime.SE_player_char(player)
    minime_character.set_detached(index, data, detached)
    data.last_character, data.SE_nav_view = "", true
    data.god_mode = controller == defines.controllers.god or nil
    data.editor_mode = controller == defines.controllers.editor or nil
    if valid(detached) then minime_character.copy_character(detached, data.dummy) end
  elseif controller == defines.controllers.character and valid(body) then
    data.god_mode, data.editor_mode, data.SE_nav_view = nil, nil, nil
    minime_character.set_detached(index, data, nil)
    local info = mod.minime_character_properties[body.name]
    local last = data.last_character
    if event.restore or not last or not mod.minime_characters[last] or
        (data.available_characters and data.available_characters[last] == false) then
      data.last_character = info and info.base_name or body.name
      if info then data.bob_class, data.flying = info.bob_class, info.flying end
    end
    data.char_entity = body
  elseif controller == defines.controllers.editor or controller == defines.controllers.god then
    data.god_mode = controller == defines.controllers.god or nil
    data.editor_mode = controller == defines.controllers.editor or nil
    data.last_character = ""
  end
  if data.last_character == nil then data.last_character = "" end
  if event.name == defines.events.on_player_respawned then data.prepared_swap, data.prepared_tick = nil, nil end
  players.refresh_selector(player, true)
  if not valid(body) or data.suspended or controller ~= defines.controllers.character then return end
  if not event.restore then minime_inventories.main_inventory_resized(player) end
  local version = minime_character.pick_character_version(player)
  if event.restore or (version and version ~= body.name) then
    minime_character.switch_characters(player, {restore = event.restore, prepared_swap = event.prepared_swap})
  else
    minime_character.copy_character(body, data.dummy)
  end
end

function players.on_player_created(event)
  if not mod.no_characters then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  set_shortcut(player, false)
  if not script.active_mods.CharacterModHelper then
    player.print({"minime-selector-mode.wrapper", {"mod-name."..script.mod_name},
      {"minime-selector-mode.disabled-no-char-scenario", script.level.level_name,
        {"?", {"mod-name."..script.level.mod_name}, script.level.mod_name}}})
  end
end

function players.on_player_joined_game(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  if mod.no_characters then return players.on_player_created(event) end
  local force = player.force
  if not mod.force_data[force.name] then mod.force_data[force.name] = {} end
  if not player.cutscene_character then players.init_player(event) end
end

function players.backup_player(event)
  local player = minime.ascertain_player(event.player_index or event.player)
  if not player or not player.connected or not valid(player.character) or not mod.player_data then return false end
  local data = mod.player_data[player.index]
  if not data then
    players.init_player(event)
    data = mod.player_data[player.index]
  end
  if not data or data.suspended or not valid(player.character) or minime_character.is_writing(player.character) then return false end
  if not valid(data.dummy) then data.dummy = players.make_dummy(player) end
  return minime_character.copy_character(player.character, data.dummy)
end

function players.on_pre_player_left_game(event)
  players.backup_player(event)
  if minime.character_selector then
    local player = game.get_player(event.player_index)
    if player then minime_gui.selector.hide_gui(player) end
  end
end

function players.remove_player(event)
  local index = event.player_index
  local data = mod.player_data and mod.player_data[index]
  local player = game.get_player(index)
  if player then
    minime_gui.remove_gui(player)
    set_shortcut(player, false)
  end
  if data then
    if owned_dummy(data.dummy, index, data) and data.dummy.name == minime.dummy_character_name then data.dummy.destroy() end
    minime_character.set_detached(index, data, nil)
    mod.player_data[index] = nil
    if data.settings and data.settings.toggle_gui_with == "shortcut" then shortcut_events(false) end
  end
  minime_forces.clear_suspension(index)
  for name in pairs(storage.minime_preview_rooms or minime.EMPTY_TAB) do
    minime_surfaces.preview_rooms.remove_one(name, index)
  end
end

function players.stop_SE_remote_view(value, options)
  local player = minime.ascertain_player(value)
  local data = player and mod.player_data[player.index]
  if not data or not data.SE_nav_view then return true end
  data.keep_last_character = options and options.keep_last_character or nil
  minime.remote_call("space-exploration", "remote_view_stop", {player = player})
  data.keep_last_character = nil
  if not valid(player.character) then return false end
  if not (options and options.keep_detached_character) then minime_character.set_detached(player.index, data, nil) end
  data.god_mode, data.SE_nav_view, data.char_entity = nil, nil, player.character
  players.backup_player({player = player})
  return true
end

return players
