-- Blueprints keep the normal locomotive names, so they stay valid without this mod.
-- (An MU twin in a blueprint would still be built from the normal item through placeable_by.)
local catalog = require("script.catalog")

local M = {}

local function is_blueprint(target)
  if not (target and target.valid) then return false end
  if target.object_name == "LuaItemStack" then
    return target.valid_for_read and target.is_blueprint and target.is_blueprint_setup()
  end
  return target.type == "blueprint" and target.valid_for_write and target.is_blueprint_setup()
end

local function remap_ready(target)
  local entities = target.get_blueprint_entities()
  if not entities then return false end
  local changed = false
  for _, entity in pairs(entities) do
    local std = catalog.std(entity.name)
    if std then
      entity.name = std
      changed = true
    end
  end
  -- Renaming a prototype is not a request to recenter the selection.
  if changed then target.set_blueprint_entities(entities, false) end
  return changed
end

function M.remap(target)
  return is_blueprint(target) and remap_ready(target) or false
end

local function selected_stack(player)
  local stack = player.cursor_stack
  while stack and stack.valid and stack.valid_for_read and stack.is_blueprint_book do
    local inventory, index = stack.get_inventory(defines.inventory.item_main), stack.active_index
    if not inventory or not index or index < 1 or index > #inventory then return end
    stack = inventory[index]
  end
  return stack
end

function M.on_setup(event)
  -- An event with an explicit destination never authorizes editing an
  -- unrelated cursor blueprint when the library record isn't writable.
  if is_blueprint(event.record) then return remap_ready(event.record) end
  if is_blueprint(event.stack) then return remap_ready(event.stack) end
  if event.record or event.stack then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local setup = player.blueprint_to_setup
  if setup and setup.valid then return M.remap(setup) end
  return M.remap(selected_stack(player))
end

function M.on_configured(event)
  if event.record or event.stack then return M.on_setup(event) end
  local player = game.get_player(event.player_index)
  if player then M.remap(selected_stack(player)) end
end

return M
