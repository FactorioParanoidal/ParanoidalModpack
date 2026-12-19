-- Embedded Bob helpers. Bio Industries also works without boblibrary.
thxbob.lib.item = thxbob.lib.item or {}
local item = thxbob.lib.item

function item.find_item(name)
  if data.raw.item and data.raw.item[name] then return data.raw.item[name], "item" end
  for kind in pairs(defines.prototypes.item) do
    if data.raw[kind] and data.raw[kind][name] then return data.raw[kind][name], kind end
  end
end

function item.exists(kind, name)
  if kind == "fluid" then return data.raw.fluid ~= nil and data.raw.fluid[name] ~= nil end
  return kind == "item" and item.find_item(name) ~= nil
end

function item.get_type(name)
  if type(name) ~= "string" then log("Item name is not a string"); return nil end
  if item.exists("fluid", name) then return "fluid" end
  local _, kind = item.find_item(name)
  return kind
end

function item.get_basic_type(name)
  local kind = item.get_type(name)
  if not kind or kind == "fluid" then return kind end
  return "item"
end

function item.get_basic_type_simple(name)
  return item.exists("fluid", name) and "fluid" or "item"
end

function item.ingredient_shape(row)
  return type(row) == "table" and type(row.name) == "string" and type(row.amount) == "number"
    and (row.type == "item" or row.type == "fluid")
end

function item.ingredient_simple(row)
  if not item.ingredient_shape(row) then
    log(debug.traceback())
    thxbob.lib.error.ingredient(row)
    return nil
  end
  local copy = table.deepcopy(row)
  if copy.type == "item" then copy.amount = math.max(1, math.floor(copy.amount)) end
  return copy
end

function item.ingredient(row)
  local copy = item.ingredient_simple(row)
  if not copy then return nil end
  if item.exists(copy.type, copy.name) then return copy end
  thxbob.lib.error.ingredient(copy)
  return nil
end

function item.result_simple(row)
  if type(row) ~= "table" or type(row.name) ~= "string" then
    thxbob.lib.error.result(row)
    return nil
  end
  local copy = table.deepcopy(row)
  copy.type = copy.type or item.get_basic_type_simple(copy.name)
  if copy.independent_probability == nil then copy.independent_probability = copy.probability end
  copy.probability = nil
  if (copy.type ~= "item" and copy.type ~= "fluid")
      or (copy.independent_probability ~= nil and type(copy.independent_probability) ~= "number") then
    thxbob.lib.error.result(copy)
    return nil
  end
  if type(copy.amount) == "number" then
    copy.amount_min, copy.amount_max = nil, nil
    if copy.type == "item" then copy.amount = copy.amount < 0 and 1 or math.floor(copy.amount) end
  elseif type(copy.amount_min) == "number" and type(copy.amount_max) == "number" then
    copy.amount = nil
    if copy.type == "item" then
      copy.amount_min = math.max(0, math.floor(copy.amount_min))
      copy.amount_max = math.max(0, math.ceil(copy.amount_max))
    end
  else
    thxbob.lib.error.result(copy)
    return nil
  end
  return copy
end

function item.result(row)
  local copy = item.result_simple(row)
  if not copy then return nil end
  if item.exists(copy.type, copy.name) then return copy end
  thxbob.lib.error.result(copy)
  return nil
end

local function matches(a, b)
  return type(a) == "table" and a.name == b.name and (a.type or item.get_basic_type_simple(a.name)) == b.type
end

local function fixed(row)
  return row and row.amount and not row.independent_probability and not row.shared_probability and not row.extra_count_fraction
end

function item.combine(first, second)
  local left, right = item.result(first), item.result(second)
  if not fixed(left) or not fixed(right) or not matches(left, right) then return nil end
  local amount = left.amount + right.amount
  if left.type == "item" and amount > 65535 then return nil end
  local stats, productivity = left.ignored_by_stats, left.ignored_by_productivity
  if right.ignored_by_stats then stats = (stats or 0) + right.ignored_by_stats end
  if right.ignored_by_productivity then productivity = (productivity or 0) + right.ignored_by_productivity end
  left.amount, left.ignored_by_stats, left.ignored_by_productivity = nil, nil, nil
  right.amount, right.ignored_by_stats, right.ignored_by_productivity = nil, nil, nil
  if not table.compare(left, right) then return nil end
  left.amount, left.ignored_by_stats, left.ignored_by_productivity = amount, stats, productivity
  return left
end

local function put(list, input, operation)
  local product = item.result(input)
  if not product or type(list) ~= "table" then return end
  for i, current in ipairs(list) do
    if matches(current, product) then
      if operation == "new" then return end
      if operation == "set" then
        list[i] = product
        for j = #list, i + 1, -1 do
          if matches(list[j], product) then table.remove(list, j) end
        end
        return
      end
      local combined = fixed(product) and item.combine(current, product)
      if combined then list[i] = combined; return end
    end
  end
  -- Separate rows preserve independent rolls, shared rolls and amount ranges.
  list[#list + 1] = product
end

function item.add(list, input) put(list, input, "add") end
function item.add_new(list, input) put(list, input, "new") end
function item.set(list, input) put(list, input, "set") end

function item.remove(list, name)
  if type(list) ~= "table" or type(name) ~= "string" then
    thxbob.lib.error.item(name)
    return
  end
  for i = #list, 1, -1 do
    if type(list[i]) == "table" and list[i].name == name then table.remove(list, i) end
  end
end

local function item_or_fluid(name)
  if type(name) ~= "string" then thxbob.lib.error.item(name); return nil end
  return item.find_item(name) or (data.raw.fluid and data.raw.fluid[name])
end

function item.hide(name)
  local prototype = item_or_fluid(name)
  if prototype then prototype.hidden = true end
end

function item.hide_entity(kind, name)
  local group = data.raw[kind]
  if group and group[name] then group[name].hidden = true end
end

function item.set_subgroup(name, subgroup)
  local prototype = item_or_fluid(name)
  if prototype and type(subgroup) == "string" then prototype.subgroup = subgroup end
end
