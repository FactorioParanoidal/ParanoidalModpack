local util = require("scripts.util")

local vehicles = {
  ["car"] = true,
  ["locomotive"] = true,
  ["spider-vehicle"] = true,
}

--- @class BuiltItemData
--- @field item ItemWithQualityID
--- @field tick uint

--- @param e EventData.on_built_entity
local function on_built_entity(e)
  local built_item = storage.built_item[e.player_index]
  if not built_item then return end
  if built_item.tick ~= e.tick then
    storage.built_item[e.player_index] = nil
    return
  end
  local entity = e.entity
  if not entity.valid then return end
  local kind = entity.type
  if kind == "entity-ghost" or kind == "tile-ghost" then return end
  if built_item.surface and built_item.surface ~= entity.surface then return end
  local item = util.resolve_cursor_item(built_item.item)
  if not item then return end
  -- An unrelated build in the same tick must not consume this attempt.
  -- Free builds can have an empty consumed-items inventory.
  if e.consumed_items.get_item_count(item) == 0 then
    local placed = item.name.place_result
    if not placed or placed.name ~= entity.name or item.quality ~= entity.quality then return end
  end
  storage.built_item[e.player_index] = nil

  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  if not player.mod_settings["cen-auto-ghost-cursor"].value then
    return
  end

  if script.active_mods["folk-justgo"] and vehicles[kind] then
    return
  end

  -- Don't do anything if the cursor stack is not empty
  local cursor_stack = player.cursor_stack
  if not cursor_stack or cursor_stack.valid_for_read or player.cursor_record or player.cursor_ghost then return end
  util.set_resolved_cursor(player, item)
end

--- @param e EventData.on_pre_build
local function on_pre_build(e)
  -- A failed attempt can leave a record without a matching build event.
  if storage.built_item[e.player_index] then storage.built_item[e.player_index] = nil end
  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  if not player.mod_settings["cen-auto-ghost-cursor"].value then
    return
  end

  local cursor_stack = player.cursor_stack
  if not cursor_stack or not cursor_stack.valid_for_read or player.cursor_record
    or cursor_stack.is_blueprint or cursor_stack.is_blueprint_book then return end

  storage.built_item[e.player_index] = {
    item = {name = cursor_stack.name, quality = cursor_stack.quality.name},
    tick = e.tick, surface = player.surface,
  }
end

--- @param e EventData.on_player_main_inventory_changed
local function on_player_main_inventory_changed(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  if not player.mod_settings["cen-auto-ghost-cursor"].value then
    return
  end

  local cursor_ghost = player.cursor_ghost
  if not cursor_ghost then return end
  local stack = player.cursor_stack
  if not stack or stack.valid_for_read or player.cursor_record
    or player.controller_type == defines.controllers.remote then return end

  local main_inventory = player.get_main_inventory()
  if not main_inventory then
    return
  end

  local count = main_inventory.get_item_count(cursor_ghost)
  if count == 0 then
    return
  end
  util.set_cursor(player, cursor_ghost)
end

local auto_ghost_cursor = {}

auto_ghost_cursor.on_init = function()
  --- @type table<uint, BuiltItemData?>
  storage.built_item = {}
end

auto_ghost_cursor.on_configuration_changed = function()
  storage.built_item = {}
end

auto_ghost_cursor.events = {
  [defines.events.on_built_entity] = on_built_entity,
  [defines.events.on_player_main_inventory_changed] = on_player_main_inventory_changed,
  [defines.events.on_pre_build] = on_pre_build,
  [defines.events.on_player_removed] = function(e) storage.built_item[e.player_index] = nil end,
}

return auto_ghost_cursor
