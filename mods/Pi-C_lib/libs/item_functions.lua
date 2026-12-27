local util = require("util")
local function name_of(value)
  local t = type(value)
  if t == "string" then return value end
  if t == "table" then return value.name or value[1] end
  if t == "userdata" and value.valid then
    if value.object_name == "LuaItemStack" and not value.valid_for_read then return end
    return value.name
  end
end

local function kind_of(value)
  if type(value) == "table" then
    if value.type == "fluid" then return "fluid" end
    if value.type == "item" or (value.type and defines.prototypes.item[value.type]) then return "item" end
  elseif type(value) == "userdata" then
    if value.object_name == "LuaFluidPrototype" then return "fluid" end
    if value.object_name == "LuaItemPrototype" or value.object_name == "LuaItemStack" then return "item" end
  end
end

local function equal(a, b)
  return a == b or (type(a) == "table" and type(b) == "table" and util.table.compare(a, b))
end

local additive = {amount = true, catalyst_amount = true, ignored_by_stats = true, ignored_by_productivity = true}
local function fixed(entry)
  return type(entry.amount) == "number" and entry.amount >= 0 and entry.amount < math.huge
    and not entry.amount_min and not entry.amount_max
    and (entry.independent_probability or 1) == 1 and not entry.shared_probability
    and (entry.extra_count_fraction or 0) == 0
end

-- Never turn two random draws into one or average two different constraints.
-- Shared properties have to match in both directions. Exclusions above the
-- per-row quantity are capped by the engine before any aggregation.
local function combine_fixed(left, right)
  if not (fixed(left) and fixed(right)) then return end
  for key, value in pairs(left) do
    if not additive[key] and not equal(value, right[key]) then return end
  end
  for key in pairs(right) do
    if not additive[key] and left[key] == nil then return end
  end
  local total = left.amount + right.amount
  if total >= math.huge or (left.type == "item" and (total > 65535 or total % 1 ~= 0)) then return end
  -- Both callers supply a fresh api.item() for the left side. Keep its
  -- original amount until all capped quantities have been checked.
  for key in pairs(additive) do
    if key ~= "amount" and (left[key] ~= nil or right[key] ~= nil) then
      local a, b = left[key] or 0, right[key] or 0
      if type(a) ~= "number" or type(b) ~= "number" or not (a >= 0 and a <= left.amount)
          or not (b >= 0 and b <= right.amount) then return end
      left[key] = a + b
    end
  end
  left.amount = total
  return left
end

return function(mod_args, common)
  common = common or _ENV[mod_args.mod_shortname]
  local api, types = {}, {}

  -- Public get_type returns the concrete item family (ammo, tool, ...), not
  -- the ingredient type. A fluid with the same name is a distinct prototype.
  function api.get_type(input)
    local name = name_of(input)
    if not name or kind_of(input) == "fluid" then return end
    if not data then
      local prototype = prototypes and prototypes.item[name]
      return prototype and prototype.type
    end
    local cached = types[name]
    if cached and data.raw[cached] and data.raw[cached][name] then return cached end
    for family in pairs(defines.prototypes.item) do
      local entries = data.raw[family]
      if entries and entries[name] then
        types[name] = family
        return family
      end
    end
    types[name] = nil
  end

  function api.get_basic_type(input)
    local name, kind = name_of(input), kind_of(input)
    if not name then return end
    if kind ~= "fluid" and api.get_type(name) then return "item" end
    if kind ~= "item" then
      local fluids = data and data.raw.fluid or (prototypes and prototypes.fluid)
      if fluids and fluids[name] then return "fluid" end
    end
  end

  function api.basic_item(input)
    common.assert(input, "table", "таблица с полями 'name' и 'amount'")
    local name = name_of(input)
    local kind = kind_of(input) or api.get_basic_type(name)
    local amount = input.amount or input[2]
    if amount == nil then
      local lo, hi = input.amount_min, input.amount_max
      if lo and hi then
        amount = (lo + hi) / 2
        if kind == "item" then amount = math.floor(amount + 0.5) end
      else
        amount = lo or hi or 1
      end
    end
    if kind == "item" then
      amount = amount > 0 and math.max(1, math.floor(amount)) or math.floor(amount)
    end
    return {name = name, type = kind, amount = amount}
  end

  -- Canonicalize without rebuilding from a whitelist: 2.1 quality bounds,
  -- fluidbox options, spoilage, tooltip flags and future fields survive.
  function api.item(input)
    common.assert(input, "table", "таблица с данными предмета/жидкости")
    local entry = table.deepcopy(input)
    entry.name = name_of(input)
    entry.type = kind_of(input) or input.type or api.get_basic_type(entry.name)
    entry.amount = input.amount or input[2]
    entry[1], entry[2] = nil, nil
    if entry.amount ~= nil then
      entry.amount_min, entry.amount_max = nil, nil
    elseif entry.amount_min == nil or entry.amount_max == nil then
      entry.amount = entry.amount_min or entry.amount_max or 1
      entry.amount_min, entry.amount_max = nil, nil
    end
    if entry.independent_probability == nil then entry.independent_probability = entry.probability end
    entry.probability = nil
    return entry
  end

  function api.combine(a, b)
    return combine_fixed(api.item(a), api.item(b))
  end

  -- A string selector prefers the declared prototype family; for a removed
  -- prototype the raw name can still be used to clean up stale references.
  function api.matches(entry, selector)
    local name = name_of(selector)
    if not name or name_of(entry) ~= name then return false end
    -- Research progress is a product but never an item, even if an item and
    -- a technology happen to have identical names.
    if type(entry) == "table" and entry.type == "research-progress" then
      return type(selector) == "table" and selector.type == "research-progress"
    end
    if type(selector) == "table" and selector.type == "research-progress" then return false end
    local kind = kind_of(selector)
    if kind then
      if kind ~= (kind_of(entry) or api.get_basic_type(name) or "item") then return false end
    else
      -- Two untyped rows of the same name have the same default family.
      local actual = kind_of(entry)
      if actual then
        local default = api.get_basic_type(name)
        if default and default ~= actual then return false end
      end
    end
    if type(selector) == "table" then
      for _, key in ipairs({"quality", "quality_min", "quality_max", "quality_change", "fluidbox_index"}) do
        if selector[key] ~= nil and not equal(selector[key], entry[key]) then return false end
      end
    end
    return true
  end

  -- The return value distinguishes an appended row (true) from an increment
  -- or an already present entry (false), as in the original API.
  function api.add(list, input)
    if not list then return false end
    local item = api.item(input)
    if not item.name then return false end
    for index, row in ipairs(list) do
      if name_of(row) == item.name then
        local combined = combine_fixed(api.item(row), item)
        if combined then list[index] = combined; return false end
      end
    end
    list[#list + 1] = item
    return true
  end

  function api.add_new(list, input)
    if not list then return false end
    local item = api.item(input)
    if not item.name then return false end
    for _, row in ipairs(list) do
      if api.matches(row, item) then return false end
    end
    list[#list + 1] = item
    return true
  end

  function api.remove(list, selector)
    if not list then return false end
    for i = #list, 1, -1 do
      if api.matches(list[i], selector) then table.remove(list, i); return true end
    end
    return false
  end

  function api.set(list, input)
    if not list then return false end
    local item = api.item(input)
    for i, row in ipairs(list) do
      if api.matches(row, item) then
        local updated = api.item(row)
        updated.amount, updated.amount_min, updated.amount_max = nil, nil, nil
        if item.temperature then updated.minimum_temperature, updated.maximum_temperature = nil, nil
        elseif item.minimum_temperature or item.maximum_temperature then updated.temperature = nil end
        for k, v in pairs(item) do updated[k] = v end
        list[i] = updated
        return true
      end
    end
    return false
  end

  return api
end
