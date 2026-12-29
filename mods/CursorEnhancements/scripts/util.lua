--- @class Util
local util = {}

--- @param player LuaPlayer
--- @return ItemWithQualityID?
function util.get_cursor_item(player)
  -- Factorio gives a real cursor stack precedence over a latent ghost.
  if player.cursor_record then return end
  local stack = player.cursor_stack
  if stack and stack.valid_for_read then
    return { name = stack.prototype, quality = stack.quality }, stack.item_number
  end
  return player.cursor_ghost
end

--- @param selected SelectedPrototypeData
function util.get_placement_items(selected)
  if selected.base_type == "item" then return {{name = selected.name}} end
  local registry = selected.base_type == "entity" and prototypes.entity
    or selected.base_type == "tile" and prototypes.tile
  local proto = registry and registry[selected.name]
  return proto and proto.items_to_place_this or {}
end

-- Cache only immutable candidates, not a player's crafting eligibility or count.
local recipes_by_item = {}

--- @param selected SelectedPrototypeData?
--- @param item_name string?
--- @return LuaCustomTable<string, LuaRecipePrototype>?
function util.get_selected_recipes(selected, item_name)
  if not selected then
    return
  end
  if selected.base_type == "recipe" then
    return { prototypes.recipe[selected.name] }
  end

  if not item_name then return end
  local recipes = recipes_by_item[item_name]
  if not recipes then
    recipes = prototypes.get_recipe_filtered({
      { filter = "has-product-item", elem_filters = { { filter = "name", name = item_name } } },
    })
    recipes_by_item[item_name] = recipes
  end
  return recipes
end

--- @param player LuaPlayer
--- @return boolean
function util.is_cheating(player)
  if script.active_mods["brave-new-world"] then
    return false
  end
  if
    player.cheat_mode
    and not (player.controller_type == defines.controllers.god and script.active_mods["space-exploration"])
  then
    return true
  end
  return player.controller_type == defines.controllers.editor
end

-- Accept legacy prototype handles but resolve both fields against the current registry.
local function prototype_name(value)
  if type(value) == "string" then return value end
  return value and value.valid and value.name or nil
end

function util.resolve_cursor_item(item)
  if not item then return end
  local name = prototype_name(item.name)
  local quality = item.quality == nil and "normal" or prototype_name(item.quality)
  local current_item, current_quality = name and prototypes.item[name], quality and prototypes.quality[quality]
  if current_item and current_item.valid and current_quality and current_quality.valid then
    return {name = current_item, quality = current_quality}
  end
end

local function find_numbered(inventory, number, item)
  for i = 1, #inventory do
    local stack = inventory[i]
    if stack.valid_for_read and stack.item_number == number and stack.name == item.name.name
      and stack.quality == item.quality then return stack, i end
  end
end

local function ghost(player, item)
  local stack = player.cursor_stack
  if not stack or stack.valid_for_read or player.cursor_record then return false end
  player.cursor_ghost = item
  local current = player.cursor_ghost
  return current ~= nil and current.name == item.name and current.quality == item.quality
end

--- @param player LuaPlayer
--- @param item ItemWithQualityID
--- @param number uint64? Only recall this physical item; do not manufacture a blank copy.
--- @return boolean success
function util.set_cursor(player, item, number)
  return util.set_resolved_cursor(player, util.resolve_cursor_item(item), number)
end

-- Only for a pair resolved in this handler, never for a saved prototype.
function util.set_resolved_cursor(player, item, number)
  local cursor = player.cursor_stack
  if not item or not cursor or player.cursor_record then return false end
  if cursor.valid_for_read and cursor.name == item.name.name and cursor.quality == item.quality
    and (not number or cursor.item_number == number) then return true end
  if player.controller_type == defines.controllers.remote then
    return not number and ghost(player, item)
  end
  local inventory = player.get_main_inventory()
  if not inventory then return false end
  if number and not find_numbered(inventory, number, item) then return false end
  if not player.clear_cursor() then return false end
  -- Clearing the cursor can change inventory ordering and raise other handlers.
  cursor, inventory = player.cursor_stack, player.get_main_inventory()
  if not cursor or cursor.valid_for_read or player.cursor_record or not inventory then return false end
  local source, slot
  if number then
    source, slot = find_numbered(inventory, number, item)
    if not source then return false end
  else
    source, slot = inventory.find_item_stack(item)
    if not source and util.is_cheating(player) then
      local spec = { name = item.name.name, quality = item.quality, count = item.name.stack_size }
      if inventory.can_insert(spec) and inventory.insert(spec) > 0 then
        source, slot = inventory.find_item_stack(item)
      end
    end
  end
  if not source or not slot or not source.valid_for_read then return not number and ghost(player, item) end
  if cursor.valid_for_read or player.cursor_record or not cursor.swap_stack(source) then return false end
  -- An empty slot is required for the hand marker. Don't infer the inventory
  -- index from the controller: temporary controllers can expose a different one.
  if inventory.valid and inventory.index and slot <= #inventory and not inventory[slot].valid_for_read
    and cursor.valid and cursor.valid_for_read then
    player.hand_location = {inventory = inventory.index, slot = slot}
  end
  return true
end

return util
