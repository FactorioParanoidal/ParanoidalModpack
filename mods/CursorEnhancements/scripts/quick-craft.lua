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

  if selected.base_type == "entity" and (selected.name == "entity-ghost" or selected.name == "tile-ghost") then
    local target = player.selected
    if not target or not target.valid or target.type ~= selected.name then return end
    selected = {
      base_type = target.type == "tile-ghost" and "tile" or "entity",
      name = target.ghost_name, derived_type = target.ghost_type,
    }
  end

  -- Prioritize items over resources
  if selected.derived_type == "resource" then
    local item = util.get_cursor_item(player)
    if item then selected = {base_type = "item", name = item.name.name} end
  end

  local target_count = player.mod_settings["cen-quick-craft-count"].value
  local function try_recipe(recipe, selected_item)
    if not recipe or not recipe.valid then return end
    local craftable_count = player.cheat_mode and math.huge or player.get_craftable_count(recipe.name)
    if craftable_count > 0 then
      local products = recipe.products
      local name, kind = selected_item, "item"
      if not selected_item then
        local main = recipe.main_product or products[1]
        name, kind = main and main.name, main and main.type
      end
      local possible_yield = 0
      for _, product in pairs(products) do
        local shared = product.shared_probability
        if product.name == name and product.type == kind and
            (product.independent_probability or 1) > 0 and (not shared or shared.max > shared.min) then
          possible_yield = possible_yield + (product.amount or product.amount_max or 0)
        end
      end
      -- Budget for the maximum ranged output; don't queue extra paid crafts to cover a random shortfall.
      if possible_yield > 0 then
        local count = math.min(craftable_count, math.ceil(target_count / possible_yield))
        return player.begin_crafting({ recipe = recipe.name, count = count }) > 0
      end
    end
  end
  if selected.base_type == "recipe" then
    try_recipe(prototypes.recipe[selected.name])
    return
  end
  -- Some modded entities have several placement items. Try them in the
  -- prototype's own order, stopping as soon as any request was accepted.
  for _, item in ipairs(util.get_placement_items(selected)) do
    for _, recipe in pairs(util.get_selected_recipes(selected, item.name) or {}) do
      if try_recipe(recipe, item.name) then return end
    end
  end
end

local quick_craft = {}

quick_craft.events = {
  ["cen-quick-craft"] = on_quick_craft,
}

return quick_craft
