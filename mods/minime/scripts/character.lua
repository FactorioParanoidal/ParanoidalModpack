local character = require("scripts.character_registry")
local snapshot = require("scripts.character_snapshot")
local crafting = require("scripts.crafting-queue")
local controllers = defines.controllers
local switching = {}

character.copy_character = snapshot.copy_character
character.initialize_properties = snapshot.initialize
character.update_logistic_slots = snapshot.logistic_slot_changed
character.is_writing = snapshot.is_writing

local function valid(body) return body and body.valid end

local function refresh(player)
  if not minime.character_selector then return end
  minime_gui.selector.gui_update(player)
  minime_gui.available.update_all_checkboxes(player)
end

local function announce(player, old, current, data, old_id)
  local event = {
    old_character = valid(old) and old or nil,
    old_unit_number = old_id or (valid(old) and old.unit_number or nil),
    new_character = valid(current) and current or nil,
    new_unit_number = valid(current) and current.unit_number or nil,
  }
  local event_id = defines.events.minime_exchanged_characters
  if event_id then
    event.player_index = player.index
    event.editor_mode, event.god_mode = data.editor_mode, data.god_mode
    script.raise_event(event_id, event)
    event.player_index, event.editor_mode, event.god_mode = nil, nil, nil
  end
  -- A listener can detach or replace the announced character synchronously.
  -- Never send a stale body to a second integration.
  if not player.valid or (current and (not valid(current) or player.character ~= current)) then return end
  if not valid(event.old_character) then event.old_character = nil end
  minime.remote_call("jetpack", "swap_jetpack_character", event)
end

-- The reverse index is also used by swaps reported while a player is detached.
-- Remove only this player's mapping, including the case of an invalid old body.
function character.set_detached(index, data, body)
  local previous, owners = data.detached_character, mod.detached_characters
  if owners and previous then
    if valid(previous) then
      local id = previous.unit_number
      if id and owners[id] == index then owners[id] = nil end
    else
      for id, owner in pairs(owners) do if owner == index then owners[id] = nil end end
    end
  end
  if valid(body) and body.unit_number then
    owners = owners or {}
    owners[body.unit_number] = index
    data.detached_character = body
  else
    data.detached_character = nil
  end
  mod.detached_characters = owners and next(owners) and owners or nil
end

local function remember_body(player, data, body)
  if not valid(body) then return end
  local info = mod.minime_character_properties[body.name]
  data.last_character = info and info.base_name or body.name
  data.char_entity, data.god_mode, data.editor_mode = body, nil, nil
  if info then data.bob_class, data.flying = info.bob_class, info.flying end
  character.set_detached(player.index, data, nil)
end
character.remember_body = remember_body

local function remember_controller(player, data)
  local controller = player.controller_type
  if controller == controllers.character then
    remember_body(player, data, player.character)
  elseif controller == controllers.god or controller == controllers.editor then
    if controller == controllers.god and valid(data.char_entity) and not data.char_entity.player then
      character.set_detached(player.index, data, data.char_entity)
    end
    data.last_character, data.char_entity = "", nil
    data.editor_mode = controller == controllers.editor or nil
    data.god_mode = controller == controllers.god or nil
  end
end

local function available(body, player)
  return valid(body) and not body.player and (not body.associated_player or body.associated_player == player)
end

local function discard_clone(clone)
  if valid(clone) and not clone.player and not clone.associated_player then clone.destroy() end
end

local function move_back(player, data)
  local body = data.detached_character
  if not valid(body) then
    if body then character.set_detached(player.index, data, nil) end
    return nil
  end
  if body.player and body.player ~= player then return false end
  if body.associated_player and body.associated_player ~= player then return false end
  local clone
  if data.settings and data.settings.character_follows_player then
    if body.surface == player.surface then
      if not body.teleport(player.position, nil, true) then return false end
    else
      clone = body.clone{position = player.position, surface = player.surface, force = player.force,
        create_build_effect_smoke = false}
      if not valid(clone) then return false end
    end
  elseif not player.teleport(body.position, body.surface, true) then
    return false
  end
  -- Cloning and teleporting can publish events before returning. A swap
  -- reported by a listener now owns the detached index, not this request.
  local target = clone or body
  if not player.valid or not player.connected or player.character or data.detached_character ~= body
      or not available(target, player) or (valid(body) and not available(body, player)) then
    if valid(body) then discard_clone(clone) end
    return false
  end
  player.character = target
  if not player.valid or player.character ~= target then
    if valid(body) then discard_clone(clone) end
    return false
  end
  character.set_detached(player.index, data, nil)
  data.char_entity = target
  if clone then
    announce(player, body, clone, data)
    if player.valid and valid(clone) and player.character == clone and available(body, player)
        and data.detached_character ~= body then body.destroy() end
  end
  return player.valid and valid(target) and player.character == target, clone ~= nil
end

local function set_flashlight(body, enabled)
  if not valid(body) then return end
  if enabled then body.enable_flashlight() else body.disable_flashlight() end
end

local function ensure_backup(player, data)
  if not valid(data.dummy) then data.dummy = minime_player.make_dummy(player) end
  return data.dummy
end

local function leave_body(player, data, options)
  local old = player.character
  local id = valid(old) and old.unit_number
  local editor = data.editor_mode == true
  if not editor and not data.god_mode then return false end
  if editor and not player.admin then return false end
  if valid(old) then
    if not crafting.capture(player, data, old) then return false end
    if not snapshot.copy_character(old, ensure_backup(player, data), options) then
      crafting.restore(player, data)
      return false
    end
  end
  -- toggle_map_editor also informs Bob's Classes and other event consumers.
  -- The game can refuse the transition even for an administrator.
  if editor ~= (player.controller_type == controllers.editor) then player.toggle_map_editor() end
  if editor ~= (player.controller_type == controllers.editor) then
    if player.character then crafting.restore(player, data) end
    return false
  end
  if not editor and player.character then
    old = player.character
    id = old.unit_number
    character.set_detached(player.index, data, old)
    player.character = nil
  end
  data.char_entity = nil
  if id then announce(player, old, nil, data, id) end
  return true
end

local function return_to_body(player, data)
  if player.controller_type == controllers.editor then
    player.toggle_map_editor()
    if player.controller_type == controllers.editor then return false end
  end
  local attached, announced = valid(player.character), false
  if not attached and data.detached_character then
    attached, announced = move_back(player, data)
    if attached == false then return false end
  end
  if attached then
    data.god_mode, data.editor_mode = nil, nil
    data.char_entity = player.character
    character.set_detached(player.index, data, nil)
    local current = player.character
    if not announced then announce(player, nil, current, data) end
    if not player.valid or not valid(current) or player.character ~= current then return false end
  end
  return true
end

local function replace_body(player, data, version, options)
  local old = player.character
  local backup = ensure_backup(player, data)
  if old and old.name == version then
    remember_body(player, data, old)
    -- A same-body switch must not cancel any queued crafts. This includes
    -- Blueprint Sandboxes returning a player with a nearly full inventory.
    crafting.restore(player, data)
    if not player.valid or not valid(old) or player.character ~= old then return false end
    return snapshot.copy_character(old, backup, options)
  end

  local old_id, position, robots, quality
  if old then
    old_id, position = old.unit_number, old.position
    robots, quality = old.following_robots, old.quality
    if not crafting.capture(player, data, old) then return false end
    if not snapshot.copy_character(old, backup, options) then
      crafting.restore(player, data)
      return false
    end
    player.character = nil
  elseif data.character_quality then
    quality = prototypes.quality[data.character_quality]
  end

  local function cancel(replacement)
    if replacement and valid(replacement) and player.character == replacement then
      player.character = nil
      replacement.destroy()
    end
    if not player.character and available(old, player) then
      player.character = old
      crafting.restore(player, data)
    end
    return false
  end
  if not player.create_character{name = version, quality = quality} then return cancel() end
  local current = player.character
  if not valid(current) then return cancel() end
  -- A created character can be offset to avoid a collision. Settle placement
  -- before swapping numbered originals or notifying other mods. A refused
  -- move still has the untouched original to return to.
  local start = current.position
  local moved = position and (start.x ~= position.x or start.y ~= position.y)
  local surface = current.surface_index
  if moved then
    local placed = current.teleport(position)
    if not player.valid or not player.connected or player.character ~= current then return false end
    if not placed or not valid(current) or current.surface_index ~= surface or not available(old, player) then
      return cancel(current)
    end
  end
  if not snapshot.copy_character(backup, current, {backup_to_player = player.index}) or
      not snapshot.exchange_numbered(old, current, backup) then return cancel(current) end
  local main = current.get_main_inventory()
  data.mirrored_main_size = main and #main or nil
  remember_body(player, data, current)
  -- The event promises a still-live old body. Restoration precedes publication:
  -- listeners must not see an empty replacement that will be reverted later.
  announce(player, old, current, data, old_id)
  if valid(current) and player.valid and player.character == current then
    for _, robot in pairs(robots or minime.EMPTY_TAB) do
      if robot.valid and robot.combat_robot_owner ~= current then robot.combat_robot_owner = current end
    end
  end
  -- Notification commits the exchange even if an observer immediately
  -- replaces the new body. Do not leave an unclaimed second inventory.
  if valid(old) and not old.player and not old.associated_player and old ~= data.detached_character then
    assert(old.destroy(), "Cannot retire previous character")
  end
  if not player.valid then return false end
  if moved and valid(current) and player.character == current and current.surface_index == surface then
    script.raise_script_teleported{entity = current, old_position = start, old_surface_index = surface}
  end
  if not (player.valid and valid(current) and player.character == current) then
    if player.valid and player.connected and valid(player.character) and player.character == old then
      crafting.restore(player, data)
    end
    return false
  end
  crafting.restore(player, data)
  return true
end

local function empty_body(body)
  for _, name in ipairs(minime.inventory_list) do
    local slots = body.get_inventory(defines.inventory["character_"..name])
    if slots and (not slots.is_empty() or (slots.supports_filters() and slots.is_filtered())) then return false end
  end
  return true
end

local function switch(player, data, options)
  local old = player.character
  if options.restore and valid(old) then
    -- A caller that moved its own items already owns the result. Never write
    -- the previous snapshot on top of populated or filtered inventories.
    local prepared = options.prepared_swap
    if prepared and prepared ~= old and valid(data.dummy) and empty_body(old) and
        (not valid(prepared) or (not prepared.player and not prepared.associated_player)) then
      if not snapshot.copy_character(data.dummy, old, {backup_to_player = player.index}) then return false end
      if not snapshot.exchange_numbered(valid(prepared) and prepared or nil, old, data.dummy) then return false end
      local main = old.get_main_inventory()
      data.mirrored_main_size = main and #main or nil
    else
      if not snapshot.copy_character(old, ensure_backup(player, data), options) then return false end
    end
    remember_body(player, data, old)
    return true
  end
  if data.last_character == "" then return leave_body(player, data, options) end
  local version = character.pick_character_version(player)
  if not version or not prototypes.entity[version] then return false end
  if not old and not return_to_body(player, data) then return false end
  return replace_body(player, data, version, options)
end

function character.can_switch(player)
  if not (player and player.valid and player.connected) then return false end
  local controller, index = player.controller_type, player.index
  if controller ~= controllers.character and controller ~= controllers.editor and controller ~= controllers.god then return false end
  local data = mod.player_data and mod.player_data[index]
  return data ~= nil and not data.suspended and not switching[index]
end

function character.switch_characters(value, flags)
  local player = minime.ascertain_player(value)
  if not character.can_switch(player) then return false end
  local index = player.index
  local data = mod.player_data[index]
  local zoom = player.zoom
  local flashlight = (player.character or player).is_flashlight_enabled()
  switching[index] = true
  local ok, result = pcall(switch, player, data, flags or minime.EMPTY_TAB)
  switching[index] = nil
  if not ok then error(result, 0) end
  if not (player.valid and player.connected) then return false end
  if not result then remember_controller(player, data) end
  set_flashlight(player, flashlight)
  set_flashlight(player.character, flashlight)
  player.zoom = zoom
  refresh(player)
  return result
end

local function event_data(event)
  local player = game.get_player(event.player_index)
  if not player or not player.connected or switching[player.index] then return end
  local data = mod.player_data and mod.player_data[player.index]
  if not data or data.suspended then return end
  return player, data
end

function character.on_pre_player_toggled_map_editor(event)
  local player = event_data(event)
  if not player or player.controller_type == controllers.editor then return end
  if valid(player.character) then minime_player.backup_player(event) end
end

function character.on_player_toggled_map_editor(event)
  local player, data = event_data(event)
  if not player then return end
  remember_controller(player, data)
  if player.character then crafting.restore(player, data) end
  refresh(player)
end

function character.on_player_controller_changed(event)
  local player, data = event_data(event)
  if not player or data.SE_nav_view then return end
  local old, new = event.old_type, player.controller_type
  if (old == controllers.character and new == controllers.god) or
      (new == controllers.character and (old == controllers.god or old == controllers.remote or old == controllers.spectator)) then
    -- Notification, not a second request to switch. A queued notification may
    -- already describe the final controller after a replacement.
    if new == controllers.character and player.character == data.char_entity and not data.god_mode then return end
    if new == controllers.god and data.god_mode and not data.char_entity then return end
    remember_controller(player, data)
    if new == controllers.character then crafting.restore(player, data) end
    refresh(player)
  end
end

function character.SE_remote_view_started(event)
  local player, data = event_data(event)
  if not player then return end
  local body = player.character
  if valid(body) then
    snapshot.copy_character(body, ensure_backup(player, data))
    -- SE performs the actual detachment after notifying other mods.
    character.set_detached(player.index, data, body)
    data.last_character, data.char_entity = "", nil
  end
  data.god_mode, data.editor_mode, data.SE_nav_view = true, nil, true
  refresh(player)
end

function character.SE_remote_view_stopped(event)
  local player, data = event_data(event)
  if not player then return end
  local body = player.character
  if valid(body) then
    local selected = data.keep_last_character and data.last_character
    remember_body(player, data, body)
    if selected then data.last_character = selected end
    if not valid(data.dummy) then data.dummy = minime_player.make_dummy(player, true) end
    snapshot.restore_properties(data, body)
    data.SE_nav_view = nil
  end
  refresh(player)
end

return character
