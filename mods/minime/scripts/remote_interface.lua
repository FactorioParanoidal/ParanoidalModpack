local interface, api = {}, {}

local function active()
  return not mod.minime_uninstalled and not mod.no_characters and mod.player_data and mod.minime_characters
end

local function require_player(value)
  local player = minime.ascertain_player(value)
  if not player then minime.arg_err(value, "игрок") end
  return player
end

function api.register_characters(names) minime_character.register(names, true) end
function api.unregister_characters(names) minime_character.register(names, false) end

-- Preserve the actual public return shape, including class and jetpack variants.
function api.get_character_list() return mod.minime_characters end

api.is_replaying_craft = require("scripts.crafting-queue").is_replaying

function api.pre_player_changed_character(value)
  if not active() then return end
  local player = require_player(value)
  local backed_up = minime_player.backup_player({player = player})
  local data = mod.player_data[player.index]
  if data then
    data.prepared_swap = backed_up and player.character or nil
    data.prepared_tick = backed_up and game.tick or nil
  end
end
api.backup_player = api.pre_player_changed_character

function api.player_changed_character(value)
  if not active() then return end
  local player = require_player(value)
  local data = mod.player_data[player.index]
  local prepared = data and data.prepared_tick == game.tick and data.prepared_swap or nil
  -- Consume before dispatch: a disconnected player, blocked controller or
  -- failed restore must not reuse a previous life's snapshot at a later call.
  if data then data.prepared_swap, data.prepared_tick = nil, nil end
  minime_player.init_player({player = player, restore = true, prepared_swap = prepared})
end

-- Compatibility for mods written before data-stage custom event prototypes.
function api.get_minime_event_id() return defines.events.minime_exchanged_characters end
function api.get_minime_event_ids()
  local ids = {}
  for _, name in pairs(minime.custom_events) do ids[name] = defines.events[name] end
  return ids
end

function api.dump(value, inventory_list)
  if not active() then return end
  local player = require_player(value)
  local data = mod.player_data[player.index]
  local dummy = data and data.dummy
  if not (dummy and dummy.valid) then return end
  if type(inventory_list) == "string" then inventory_list = {inventory_list} end
  for _, name in pairs(inventory_list or minime.inventory_list) do
    local id = defines.inventory["character_"..name]
    local slots = id and dummy.get_inventory(id)
    if slots and slots.valid then
      minime.writeDebug("Инвентарь %s:", {name}, "line")
      for i = 1, #slots do
        local item = slots[i]
        if item.valid_for_read then
          minime.writeDebug("%s: %s (%s), %s", {i, item.name, item.count, item.quality.name}, "line")
        end
      end
    end
  end
end

local function body(entity)
  if entity and entity.valid and entity.type == "character" then return entity end
end

-- This is a notification, not a GUI click. It can arrive for a character
-- on a different selector page, before a player joins, or while detached.
function api.on_character_swapped(event)
  if not active() or type(event) ~= "table" then return end
  local old, new = body(event.old_character), body(event.new_character)
  if event.new_character and not new then return end
  local old_id = event.old_unit_number or (old and old.unit_number)
  local owner = old_id and mod.detached_characters and mod.detached_characters[old_id]
  local player = (event.player_index and game.get_player(event.player_index)) or
    (new and new.player) or (owner and game.get_player(owner)) or (old and old.player) or
    (new and new.associated_player) or (old and old.associated_player)
  if not player or not player.valid then return end
  local index = player.index
  local data = mod.player_data[index]
  if not data or data.suspended then return end
  if new and ((new.player and new.player ~= player) or (new.associated_player and new.associated_player ~= player)) then return end
  if player.connected and player.character and new and player.character ~= new and owner ~= index then return end
  local info = new and mod.minime_character_properties and mod.minime_character_properties[new.name]
  if owner == index and not (new and new.player) then
    minime_character.set_detached(index, data, new)
    if info then data.bob_class, data.flying = info.bob_class, info.flying end
    return
  end
  if new then
    if not info then return end
    minime_character.remember_body(player, data, new)
    if player.connected and player.character == new then minime_player.update_armor({player_index = index}) end
  else
    if not (event.god_mode or event.editor_mode or old or old_id) then return end
    data.last_character, data.char_entity = "", nil
    data.god_mode, data.editor_mode = event.god_mode, event.editor_mode
    if old and not old.player then minime_character.set_detached(index, data, old) end
  end
  if minime.character_selector and player.connected then
    minime_gui.selector.gui_update(player)
    minime_gui.available.update_all_checkboxes(player)
  end
end

function api.get_character_basename(value)
  local player = minime.ascertain_player(value)
  if player and active() then return minime_character.get_character_basename(player) end
end

function api.bob_class_pick_character(value, class_data)
  if not active() then return end
  local player = require_player(value)
  local data = mod.player_data[player.index]
  if not data then return end
  data.bob_class = class_data and class_data.class_name
  return minime_character.pick_character_version(player)
end

function api.bob_classes_update()
  if mod.minime_uninstalled or mod.no_characters then return end
  if not mod.player_data then init({name = "on_init"})
  elseif active() then minime_character.update_character_list() end
end

function api.on_entity_died(event)
  if active() and mod.minime_corpses then minime_corpse.on_entity_died(event) end
end

function api.main_inventory_resized(value)
  if active() then minime_inventories.main_inventory_resized(value) end
end

local attached = false
function interface.attach_interfaces()
  if not remote.interfaces.minime then
    remote.add_interface("minime", api)
    attached = true
  end
end

function interface.detach_interfaces()
  if attached then
    remote.remove_interface("minime")
    attached = false
  end
end

return interface
