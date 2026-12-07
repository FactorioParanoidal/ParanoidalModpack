local util = require("scripts.util")

local crafting_controllers = {
  [defines.controllers.character] = true,
  [defines.controllers.god] = true,
}

--- @param e EventData.CustomInputEvent
local function on_quick_craft(e)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end

  if not crafting_controllers[player.controller_type] then
    return
  end

  local selected = e.selected_prototype
  if not selected then
    return
  end

  if selected.base_type == "entity" and selected.name == "entity-ghost" then
    -- Get ghost entity name
    local real_selected = player.selected
    if not real_selected or real_selected.name ~= "entity-ghost" then
      return
    end
    selected.name = real_selected.ghost_name
  end

  -- Prioritize items over resources
  if selected.derived_type == "resource" then
    local cursor_stack = player.cursor_stack
    local cursor_ghost = player.cursor_ghost
    if cursor_stack and cursor_stack.valid_for_read then
      selected = {
        base_type = "item",
        derived_type = cursor_stack.type,
        name = cursor_stack.name,
        quality = cursor_stack.quality.name,
      }
    elseif cursor_ghost then
      selected = {
        base_type = "item",
        derived_type = cursor_ghost.type,
        name = cursor_ghost.name.name,
        quality = cursor_ghost.quality.name,
      }
    end
  end

  local selected_item = selected.base_type ~= "recipe" and util.get_selected_item(selected) or nil
  local recipes = util.get_selected_recipes(selected, selected_item)
  if not recipes then
    return
  end
  local target_count = player.mod_settings["cen-quick-craft-count"].value
  for _, recipe in pairs(recipes) do
    local craftable_count = player.cheat_mode and math.huge or player.get_craftable_count(recipe.name)
    if craftable_count > 0 then
      local main = recipe.main_product or recipe.products[1]
      local name = selected_item or (main and main.name)
      local kind = selected_item and "item" or (main and main.type)
      local possible_yield = 0
      for _, product in pairs(recipe.products) do
        local shared = product.shared_probability
        if product.name == name and product.type == kind and
            (product.independent_probability or 1) > 0 and (not shared or shared.max > shared.min) then
          possible_yield = possible_yield + (product.amount or product.amount_max or 0)
        end
      end
      -- Budget for the maximum ranged output; don't queue extra paid crafts to cover a random shortfall.
      if possible_yield > 0 then
        local count = math.min(craftable_count, math.ceil(target_count / possible_yield))
        if player.begin_crafting({ recipe = recipe.name, count = count }) > 0 then break end
      end
    end
  end
end

local quick_craft = {}

quick_craft.events = {
  ["cen-quick-craft"] = on_quick_craft,
}

return quick_craft
