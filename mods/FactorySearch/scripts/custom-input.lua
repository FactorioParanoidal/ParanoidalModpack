CustomInput = {}

---@param event EventData.on_lua_shortcut|EventData.CustomInputEvent
local function on_shortcut_pressed(event)
  if event.prototype_name and event.prototype_name ~= "search-factory" then return end
  local player = game.get_player(event.player_index)
  if not player then return end
  local player_data = storage.players[event.player_index]
  SearchGui.toggle(player, player_data)
end

---@param event EventData.CustomInputEvent
local function open_search_prototype_pressed(event)
  local player = game.get_player(event.player_index)
  if not player then return end
  local player_data = storage.players[event.player_index]
  if event.selected_prototype then
    local selected = event.selected_prototype
    local name, base, quality = selected.name, selected.base_type, selected.quality
    local kind, product
    if name == "entity-ghost" or name == "tile-ghost" then
      local ghost = player.selected
      if ghost and ghost.valid and ghost.name == name then
        base = name == "tile-ghost" and "tile" or "entity"
        name, quality = ghost.ghost_name, ghost.quality.name
      end
    end
    -- An item, a recipe and a fluid may all share an internal name.
    if base == "entity" or base == "tile" then
      local proto
      if base == "tile" then proto = prototypes.tile[name] else proto = prototypes.entity[name] end
      local items = proto and proto.items_to_place_this
      if items and items[1] and selected.derived_type ~= "resource" then
        name, kind = items[1].name, "item"
      elseif proto and base == "entity" then
        local products = proto.mineable_properties.products
        product = products and products[1]
      end
    elseif base == "recipe" and prototypes.recipe[name] then
      local recipe = prototypes.recipe[name]
      product = recipe.main_product
      if not product then
        local products = recipe.products
        if #products == 1 then product = products[1] else
          for _, candidate in ipairs(products) do
            if candidate.name == name then product = candidate; break end
          end
        end
      end
    elseif base == "fluid" and prototypes.fluid[name] then
      kind = "fluid"
    elseif base == "virtual-signal" and prototypes.virtual_signal[name] then
      kind = "virtual"
    elseif base == "item" and prototypes.item[name] then
      kind = "item"
    end
    if product and (product.type == "item" or product.type == "fluid") then
      name, kind = product.name, product.type
    end
    if not kind then
      player.play_sound{path = "utility/cannot_build"}
      player.create_local_flying_text{text = { "search-gui.invalid-item" }, create_at_cursor = true}
      return
    end
    player_data = SearchGui.open(player, player_data)
    if not player_data then return end
    local refs = player_data.refs
    refs.item_select.elem_value = {type = kind, name = name, quality = kind == "item" and quality or nil}
    SearchGui.start_search(player, player_data)
  end
end

CustomInput.events = {
  [defines.events.on_lua_shortcut] = on_shortcut_pressed,
  [prototypes.custom_input["search-factory"]] = on_shortcut_pressed,
  [prototypes.custom_input["open-search-prototype"]] = open_search_prototype_pressed,
}
return CustomInput