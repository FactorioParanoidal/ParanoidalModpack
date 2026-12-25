--- Searches table for given value
--- Returns index if found, nil otherwise
local function table_find(list, value, numeric_only)
  for index, current in pairs(list) do
    if (not numeric_only or type(index) == "number") and
        (current == value or (type(current) == "table" and type(value) == "table" and table.compare(current, value))) then
      return index
    end
  end
end

-- Inserts the new item into the table only if it doesn't already exist. (Index optional.)
function bobmods.lib.safe_insert(array, new_item, index)
  if table_find(array, new_item) == nil then
    if index then
      table.insert(array, math.min(index, #array + 1), new_item)
    else
      table.insert(array, new_item)
    end
  end
end

-- Numeric keys denote complete list entries, not fields to merge by position.
function bobmods.lib.table_merge(target, source)
  for key, value in pairs(source) do
    if type(key) == "number" then
      if table_find(target, value, true) == nil then
        target[#target + 1] = type(value) == "table" and table.deepcopy(value) or value
      end
    elseif type(value) == "table" and type(target[key]) == "table" then
      bobmods.lib.table_merge(target[key], value)
    else
      target[key] = type(value) == "table" and table.deepcopy(value) or value
    end
  end
end

function bobmods.lib.minable_result_check(object)
  if type(object) ~= "table" then
    log("Cannot change results: resource has no minable definition.")
    return nil
  end
  object.results = object.results or {}
  if object.result then
    local row = { type = "item", name = object.result, amount = object.count or 1 }
    -- An ore may be declared before its product; conversion is not validation.
    local found = false
    for _, existing in ipairs(object.results) do
      if (existing.name or existing[1]) == row.name and (existing.type or "item") == "item" then found = true; break end
    end
    if not found then object.results[#object.results + 1] = row end
    object.result, object.count = nil, nil
  end
  return object.results
end

function bobmods.lib.belt_speed_ips(ips)
  return ips * 1 / 480
end

--takes an item/fluid/entity(maybe even recipe) and returns a complete icons array.
--if it has no icons= tag, it builds one from icon and icon_size.
--Example use bobmods.lib.icons_from_item(data.raw.item.wood)
function bobmods.lib.icons_from_item(item)
  if item and type(item) == "table" then
    local icons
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
