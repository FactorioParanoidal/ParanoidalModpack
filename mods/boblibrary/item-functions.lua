bobmods.lib.item = bobmods.lib.item or {}
local item = bobmods.lib.item

-- Item and fluid IDs have independent namespaces, even for blueprint parameters.
-- Do not cache misses: other mods can register more prototypes between calls.
function item.find_item(name)
  if data.raw.item and data.raw.item[name] then return data.raw.item[name], "item" end
  for kind in pairs(defines.prototypes.item) do
    local group = data.raw[kind]
    if group and group[name] then return group[name], kind end
  end
end

function item.exists(kind, name)
  if kind == "fluid" then return data.raw.fluid ~= nil and data.raw.fluid[name] ~= nil end
  return kind == "item" and item.find_item(name) ~= nil
end

function item.get_type(name)
  if type(name) ~= "string" then
    log("Item name is not a string")
    return nil
  end
  if item.exists("fluid", name) then return "fluid" end
  local _, kind = item.find_item(name)
  return kind
end

function item.get_basic_type(name)
  local kind = item.get_type(name)
  if kind == "fluid" or kind == nil then return kind end
  return "item"
end

function item.get_basic_type_simple(name)
  return item.exists("fluid", name) and "fluid" or "item"
end

-- The cleanup pass can inspect a row without allocating a normalized copy.
-- It runs before later mods' final fixes, so shape alone must not resolve IDs.
function item.ingredient_shape(row)
  if type(row) ~= "table" then return false end
  if type(row.name) ~= "string" then return false, "Unable to determine an ingredient name" end
  if type(row.amount) ~= "number" then return false, "Unable to determine an ingredient amount" end
  if row.type ~= "item" and row.type ~= "fluid" then return false, "Unable to determine an ingredient type" end
  return true
end

-- Accept a positional item while mods are still building their bills. Only
-- explicit fluid rows are fluids; an item can have exactly the same ID.
local function named(row)
  if type(row) ~= "table" or (row.type and row[1] == nil and row[2] == nil) then return row end
  local copy = table.deepcopy(row)
  copy.name, copy.amount = row.name or row[1], row.amount or row[2]
  copy[1], copy[2] = nil, nil
  copy.type = row.type or "item"
  return copy
end

function item.ingredient_simple(row)
  local original = row
  row = named(row)
  local valid, message = item.ingredient_shape(row)
  if not valid then
    log(debug.traceback())
    if message then log(message) end
    return nil
  end
  local copy = row == original and table.deepcopy(row) or row
  if copy.type == "item" then
    copy.amount = math.max(1, math.floor(copy.amount))
    if copy.amount > 65535 then return nil end
  elseif copy.amount <= 0 then return nil end
  return copy
end

function item.ingredient(row)
  local copy = item.ingredient_simple(row)
  if copy and item.exists(copy.type, copy.name) then return copy end
  log(debug.traceback())
  bobmods.lib.error.ingredient(row)
  return nil
end

function item.result_simple(row)
  -- Positional results already get a private copy in named(). Named,
  -- untyped Bob results keep their fluid-first lookup below.
  local original = row
  if type(row) == "table" and row[1] then row = named(row) end
  if type(row) ~= "table" or type(row.name) ~= "string" then
    log(debug.traceback())
    log("Unable to determine a result name")
    return nil
  end
  local copy = row == original and table.deepcopy(row) or row
  copy.type = copy.type or item.get_basic_type_simple(copy.name)
  if copy.independent_probability == nil then copy.independent_probability = copy.probability end
  copy.probability = nil
  if (copy.type ~= "item" and copy.type ~= "fluid")
      or (copy.independent_probability ~= nil and type(copy.independent_probability) ~= "number") then
    log(debug.traceback())
    bobmods.lib.error.result(copy)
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
    log(debug.traceback())
    log("Unable to determine a result amount")
    return nil
  end
  return copy
end

function item.result(row)
  local copy = item.result_simple(row)
  if copy and item.exists(copy.type, copy.name) then return copy end
  log(debug.traceback())
  bobmods.lib.error.result(row)
  return nil
end

local function same_product(row, product)
  return type(row) == "table" and (row.name or row[1]) == product.name
    and (row.type or (row[1] and "item") or item.get_basic_type_simple(row.name)) == product.type
end

-- A second product can have its own roll or share one with other rows. Summing
-- amounts or averaging probabilities changes the distribution, not just its mean.
local function deterministic(row)
  return row.amount ~= nil and row.independent_probability == nil
    and row.shared_probability == nil and row.extra_count_fraction == nil
end

local function combine_fixed(left, right)
  if not same_product(left, right) or not deterministic(left) or not deterministic(right) then return nil end
  local amount = left.amount + right.amount
  if left.type == "item" and amount > 65535 then return nil end
  local stats, productivity = left.ignored_by_stats, left.ignored_by_productivity
  local other_stats, other_productivity = right.ignored_by_stats, right.ignored_by_productivity
  if left.type == "item" and (stats or 0) + (other_stats or 0) > 65535 then return nil end
  -- Each product defaults to its own ignored_by_stats. An exclusion larger
  -- than that row's yield cannot cancel a different row's productivity.
  local ignored = math.min(left.amount, productivity or stats or 0)
    + math.min(right.amount, other_productivity or other_stats or 0)
  -- Compare all non-additive fields, including quality, freshness, temperature
  -- and optional fluidbox indices. Both rows are private normalized copies.
  left.amount, left.ignored_by_stats, left.ignored_by_productivity = nil, nil, nil
  right.amount, right.ignored_by_stats, right.ignored_by_productivity = nil, nil, nil
  if not table.compare(left, right) then return nil end
  left.amount = amount
  if stats or other_stats then left.ignored_by_stats = (stats or 0) + (other_stats or 0) end
  if productivity or other_productivity or ignored ~= (left.ignored_by_stats or 0) then
    left.ignored_by_productivity = ignored
  end
  return left
end

function item.combine(first, second)
  local left, right = item.result(first), item.result(second)
  if left and right then return combine_fixed(left, right) end
end

function item.add(list, input)
  local product = item.result(input)
  if type(list) ~= "table" or not product then return end
  if deterministic(product) then
    for i, current in ipairs(list) do
      if same_product(current, product) then
        local left = item.result_simple(current)
        local merged = left and combine_fixed(left, table.deepcopy(product))
        if merged then
          list[i] = merged
          return
        end
      end
    end
  end
  list[#list + 1] = product
end

function item.add_new(list, input)
  local product = item.result(input)
  if type(list) ~= "table" or not product then return end
  for _, current in ipairs(list) do
    if same_product(current, product) then return end
  end
  list[#list + 1] = product
end

-- A plain name retains the legacy all-types behaviour. Known fluid or item
-- callers can opt in to a specific namespace, even for already removed IDs.
function item.remove(list, name, kind)
  if type(list) ~= "table" or type(name) ~= "string" or (kind ~= nil and kind ~= "item" and kind ~= "fluid") then
    log(debug.traceback())
    bobmods.lib.error.item(name)
    return
  end
  for i = #list, 1, -1 do
    local row = list[i]
    if type(row) == "table" and (row.name or row[1]) == name and (not kind or (row.type or "item") == kind) then
      table.remove(list, i)
    end
  end
end

function item.set(list, input)
  local product = item.result(input)
  if type(list) ~= "table" or not product then return end
  for i, current in ipairs(list) do
    if same_product(current, product) then
      list[i] = product
      for j = #list, i + 1, -1 do
        if same_product(list[j], product) then table.remove(list, j) end
      end
      return
    end
  end
  list[#list + 1] = product
end

local function item_or_fluid(name)
  if type(name) == "string" then
    return item.find_item(name) or (data.raw.fluid and data.raw.fluid[name])
  end
  log(debug.traceback())
  bobmods.lib.error.item(name)
end

function item.hide(name)
  local prototype = item_or_fluid(name)
  if prototype then prototype.hidden = true end
end

function item.hide_entity(kind, name)
  if type(kind) ~= "string" or type(name) ~= "string" then
    log(debug.traceback())
    bobmods.lib.error.item(name)
    return
  end
  local group = data.raw[kind]
  if group and group[name] then group[name].hidden = true end
end

function item.set_subgroup(name, subgroup)
  local prototype = item_or_fluid(name)
  if prototype and type(subgroup) == "string" then prototype.subgroup = subgroup end
end
