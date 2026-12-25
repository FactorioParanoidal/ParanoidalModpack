local remote_interface = {}

local on_item_selected = script.generate_event_name()

local on_external_item_callback = nil

--- Open the search GUI for a player with the given item pre-selected.
---@param player LuaPlayer
---@param search_value SignalID
function remote_interface.search(player, search_value)
  if not (player and player.valid) then return end
  local player_data = SearchGui.open(player, storage.players[player.index])
  if not player_data then return end
  player_data.refs.item_select.elem_value = search_value
  SearchGui.start_search(player, player_data)
end

function remote_interface.get_on_item_selected()
  return on_item_selected
end

function remote_interface.interop_version()
  return 1
end

remote.add_interface("factory-search", remote_interface)

-- v1 listeners only require item_name. Use the optional discriminator when
-- available: item and fluid prototypes may share that internal name.
local function selection_kind(name, kind)
  if type(name) ~= "string" or name == "" then return end
  if (not kind or kind == "item") and prototypes.item[name] then return "item" end
  if (not kind or kind == "fluid") and prototypes.fluid[name] then return "fluid" end
end

local function raise_item_selected(player_index, item_name, item_type)
  script.raise_event(on_item_selected, {
    player_index = player_index,
    item_name = item_name,
    item_type = item_type or "item",
  })
end

local function subscribe_to_events()
  for iface, functions in pairs(remote.interfaces) do
    if iface == "factory-search" then goto continue end

    if functions["get_on_item_selected"] then
      local event_id = remote.call(iface, "get_on_item_selected")
      if event_id and event_id ~= on_item_selected then
        local source_iface = iface
        script.on_event(event_id, function(e)
          if not e.player_index then return end
          local player = game.get_player(e.player_index)
          if not player then return end
          local kind = selection_kind(e.item_name, e.item_type)
          if kind and on_external_item_callback then
            on_external_item_callback(e.player_index, e.item_name, source_iface, kind)
          end
        end)
        log("FactorySearch: subscribed to " .. iface .. ".get_on_item_selected")
      end
    end

    ::continue::
  end
end

local function add_recent_item(player_index, item_name, source, item_type)
  if not storage.recent_external_items then
    storage.recent_external_items = {}
  end
  local list = storage.recent_external_items[player_index]
  if not list then
    list = {}
    storage.recent_external_items[player_index] = list
  end

  local latest = list[1]
  if latest and latest.item_name == item_name and latest.item_type == item_type and latest.source == source then
    return false
  end
  -- Untyped entries from older saves keep the original item-first resolution.
  for i = #list, 1, -1 do
    if list[i].item_name == item_name and selection_kind(item_name, list[i].item_type) == item_type then
      table.remove(list, i)
    end
  end

  table.insert(list, 1, { item_name = item_name, item_type = item_type, source = source })
  for i = #list, 6, -1 do list[i] = nil end
  return true
end

local function set_on_external_item_callback(cb)
  on_external_item_callback = cb
end

return {
  selection_kind = selection_kind,
  raise_item_selected = raise_item_selected,
  subscribe_to_events = subscribe_to_events,
  add_recent_item = add_recent_item,
  set_on_external_item_callback = set_on_external_item_callback,
}
