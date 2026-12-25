local util = require("scripts.util")

-- Build only used subgroups, with the original filter and its iteration order.
local subgroups = {}
local function get_subgroup(name)
  local group = subgroups[name]
  if group then return group end
  local items, by_name = {}, {}
  for _, item in pairs(prototypes.get_item_filtered({ { filter = "subgroup", subgroup = name } })) do
    if not item.has_flag("spawnable") and not item.has_flag("only-in-cursor") and not item.hidden then
      local index = #items + 1
      items[index], by_name[item.name] = item, index
    end
  end
  group = {items = items, by_name = by_name}
  subgroups[name] = group
  return group
end

--- @param e EventData.CustomInputEvent
--- @param delta integer
local function scroll_item(e, delta)
  local player = game.get_player(e.player_index)
  if not player then
    return
  end
  local item = util.get_cursor_item(player)
  if not item then
    return
  end
  local subgroup_name = item.name.subgroup and item.name.subgroup.name
  if not subgroup_name then
    return
  end
  local subgroup = get_subgroup(subgroup_name)
  local index = subgroup.by_name[item.name.name]
  if not index then
    return
  end
  local new_item = subgroup.items[index + delta]
  if not new_item then
    return
  end
  if not util.set_cursor(player, { name = new_item, quality = item.quality }) then
    return
  end
  --- @type LocalisedString
  local text = { "", "[img=item/" .. new_item.name .. "]", new_item.localised_name }
  if item.quality ~= prototypes.quality.normal then
    text[#text + 1] = { "", " (", item.quality.localised_name, ")" }
  end
  player.create_local_flying_text({ text = text, create_at_cursor = true })
end

local scroll_subgroup = {}

scroll_subgroup.events = {
  --- @param e EventData.CustomInputEvent
  ["cen-scroll-next"] = function(e)
    scroll_item(e, 1)
  end,
  --- @param e EventData.CustomInputEvent
  ["cen-scroll-previous"] = function(e)
    scroll_item(e, -1)
  end,
}

return scroll_subgroup
