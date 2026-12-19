local BioInd = require('common')('Bio_Industries_2')

-- Merges table2's contents into table1.
function thxbob.lib.table_merge(table1, table2)
  for index, value in pairs(table2) do
    if type(value) == "table" then
      if type(table1[index]) == "table" then
        thxbob.lib.table_merge(table1[index], table2[index])
      else
        table1[index] = util.table.deepcopy(table2[index])
      end
    else
      table1[index] = value
    end
  end
end

function thxbob.lib.minable_result_check(object)
  if object then
    if object.results == nil then
      object.results = {}
    end

    if object.result then
      local item = { type = "item", name = object.result, amount = object.count or 1 }
      for _, row in ipairs(object.results) do
        if row.name == item.name and row.type ~= "fluid" then item = nil; break end
      end
      if item then table.insert(object.results, item) end
      object.result, object.count = nil, nil
    end
  else
    log("Cannot change results: resource has no minable definition.")
  end
end

function thxbob.lib.belt_speed_ips(ips)
  return ips * 1 / 480
end

--Inserts the new item into the table only if it doesn't already exist. (Index optional. Designed to insert strings only.)
function thxbob.lib.safe_insert(array, new_item, index)
  for _, item in pairs(array) do
    if item == new_item then return end
  end
  table.insert(array, index and math.min(index, #array + 1) or #array + 1, new_item)
end

--takes an item/fluid/entity(maybe even recipe) and returns a complete icons array.
--if it has no icons= tag, it builds one from icon and icon_size.
--Example use thxbob.lib.icons_from_item(data.raw.item.wood)
function thxbob.lib.icons_from_item(item)
  if item and type(item) == "table" then
    local icons = {}
    if item.icons then
      icons = table.deepcopy(item.icons)
    elseif item.icon then
      icons = { { icon = item.icon, icon_size = item.icon_size or 64 } }
    else
      icons = nil
      log(debug.traceback())
      log(tostring(item.name) .. " has no valid icons.")
    end
    return icons
  end
  log(debug.traceback())
  log("object does not exist.")
  return nil
end
