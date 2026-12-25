local util = require("util")

local make_layered_icon = require("data.icon")

local function make_crane_item(itemName, newName, wide)
  local item = util.table.deepcopy(data.raw["item"][itemName])
  make_layered_icon(item,wide)
  item.name = newName
  item.place_result = newName
  item.stack_size = 10
  item.localised_name, item.localised_description = nil, nil
  data:extend({item})
end
return make_crane_item
