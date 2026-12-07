--- @class Util
local util = {}

--- @param player LuaPlayer
--- @return ItemWithQualityID?
function util.get_cursor_item(player)
  local cursor_ghost = player.cursor_ghost
  if cursor_ghost then
    return cursor_ghost
  end
  local cursor_stack = player.cursor_stack
  if cursor_stack and cursor_stack.valid_for_read then
    return { name = cursor_stack.prototype, quality = cursor_stack.quality }
  end
end

--- @param selected SelectedPrototypeData?
--- @return string?
function util.get_selected_item(selected)
  if not selected then
    return
  end
  local type = selected.base_type
  if type == "item" then
    return selected.name
  elseif type == "entity" then
    local entity = prototypes.entity[selected.name]
    local item = entity and (entity.items_to_place_this or {})[1]
    if item then
      return item.name
    end
  elseif type == "recipe" then
    local recipe = prototypes.recipe[selected.name]
    local product = recipe and recipe.products[1]
    if product and product.type == "item" then
      return product.name
    end
  end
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
  local name, quality = prototype_name(item.name), prototype_name(item.quality)
  local current_item, current_quality = name and prototypes.item[name], quality and prototypes.quality[quality]
  if current_item and current_item.valid and current_quality and current_quality.valid then
    return {name = current_item, quality = current_quality}
  end
end

--- @param player LuaPlayer
--- @param item ItemWithQualityID
--- @return boolean success
function util.set_cursor(player, item)
  item = util.resolve_cursor_item(item)
  if not item then return false end
  if player.controller_type == defines.controllers.remote then
    player.cursor_ghost = item
    return true
  end
  local inventory = player.get_main_inventory()
  if not inventory then
    return false
  end
  local cursor_stack = player.cursor_stack
  if not cursor_stack or not player.clear_cursor() then
    return false
  end
  local inventory_stack, stack_index = inventory.find_item_stack(item)
  if not inventory_stack or not stack_index then
    local spec = { name = item.name.name, quality = item.quality, count = item.name.stack_size }
    if util.is_cheating(player) and inventory.can_insert(spec) then
      inventory.insert(spec)
      inventory_stack, stack_index = inventory.find_item_stack(item)
    else
      player.cursor_ghost = item
      return true
    end
  end
  --- @cast inventory_stack LuaItemStack
  --- @cast stack_index uint
  if not cursor_stack.transfer_stack(inventory_stack) then
    return false
  end
  local inventory_def
  if player.controller_type == defines.controllers.character then
    inventory_def = defines.inventory.character_main
  elseif player.controller_type == defines.controllers.editor then
    inventory_def = defines.inventory.editor_main
  elseif player.controller_type == defines.controllers.god then
    inventory_def = defines.inventory.god_main
  end
  player.hand_location = { inventory = inventory_def, slot = stack_index }
  return true
end

return util
