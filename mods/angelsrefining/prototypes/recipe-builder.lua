local RB = {}
local fallbacks = {
  item = {},
  fluid = {},
}

local item_subtypes = { -- add additional item subtypes here as necessary for recipes
  "item",
  "tool",
  "ammo",
}

local function check_raw_for(i_type, i_name)
  if i_type == "item" then
    local dr = data.raw
    for _, it in pairs(item_subtypes) do
      local result = dr[it] and dr[it][i_name]
      if result and not result.hidden then
        return result
      end
    end
    return nil
  else
    return data.raw[i_type][i_name]
  end
end

RB.set_fallback = function(i_type, i_name, fb_list, i_condition) -- i_type either "item" or "fluid", i_name the name of the item, fb_list a table containing subtables { name, multiplier, condition } where item_name is a string, multiplier is a positive number (defaults to 1), and condition is a function taking i_type and i_name as arguments and returning a boolean (defaults to return true) can also be formatted { name = name, multiplier = multiplier, condition = condition }, condition (optional) is like the condition field in a subtable of fb_list but for i_name
  local parent = fallbacks[i_type]
  if parent then
    if parent[i_name] ~= nil then
      -- fallback already exists
    elseif check_raw_for(i_type, i_name) and (not i_condition or i_condition(i_type, i_name)) then
      parent[i_name] = nil
    else
      local sentinel = true
      for _, fb in pairs(fb_list) do
        local n, m, c
        if fb[1] then
          n, m, c = fb[1], fb[2] or 1, fb[3]
        else
          n, m, c = fb.name, fb.multiplier or 1, fb.condition
        end
        if check_raw_for(i_type, n) and (not c or c(i_type, n)) then
          parent[i_name] = { n, m }
          sentinel = false
          break
        end
      end
      if sentinel then
        parent[i_name] = { "fallback-sentinel", 0 }
      end
    end
  end
end

local function get_fallback(i_type, i_name)
  local parent = fallbacks[i_type]
  if parent then
    local fb = parent[i_name]
    if fb then
      return fb[1], fb[2]
    end
  end
  return i_name, 1
end

local function equal(a, b)
  if a == b then return true end
  if type(a) ~= "table" or type(b) ~= "table" then return false end
  for k, v in pairs(a) do if not equal(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

local function same_metadata(a, b, skip_productivity)
  local function ignored(k)
    return k == "name" or k == "type" or k == "amount" or k == "amount_min" or k == "amount_max"
      or k == 1 or k == 2 or (skip_productivity and k == "ignored_by_productivity")
  end
  for k, v in pairs(a) do if not ignored(k) and not equal(v, b[k]) then return false end end
  for k in pairs(b) do if not ignored(k) and a[k] == nil then return false end end
  return true
end

local function has_roll(row)
  return row.independent_probability ~= nil or row.shared_probability ~= nil or row.probability ~= nil
    or row.extra_count_fraction ~= nil
end

RB.same_alias = function(a, b, is_ingredient)
  if not same_metadata(a, b) then return false end
  if is_ingredient then return true end
  return (a.amount or a[2]) ~= nil and (a.amount or a[2]) == (b.amount or b[2])
    and not has_roll(a) and not has_roll(b) and not a.ignored_by_stats and not a.ignored_by_productivity
end

local function check_ingredients(ingredients, recipe_name)
  if not ingredients then return end
  local ingredient_map = {
    item = {},
    fluid = {},
  }

  local i, l = 1, #ingredients
  while i <= l do
    local item = ingredients[i]
    if item.type and item.name then
      local name, multiplier = get_fallback(item.type, item.name)
      local amount = item.amount * multiplier
      if item.type == "item" then amount = math.ceil(amount) end
      local j = ingredient_map[item.type][name]
      if amount == 0 then -- delete ingredient on fallback sentinel
        table.remove(ingredients, i)
        l = l - 1
      else
        if name ~= item.name or amount ~= item.amount then
          item = table.deepcopy(item)
          item.name, item.amount = name, amount
          ingredients[i] = item
        end
        if j then
          local previous = ingredients[j]
          -- The engine does not accept duplicate ingredients. Do not silently flatten different constraints.
          assert(same_metadata(previous, item), "Incompatible Angels ingredient fallback in " .. recipe_name .. ": " .. name)
          previous = table.deepcopy(previous)
          previous.amount = previous.amount + amount
          if item.ignored_by_stats then previous.ignored_by_stats = previous.ignored_by_stats + item.ignored_by_stats end
          ingredients[j] = previous
          table.remove(ingredients, i)
          l = l - 1
        else
          ingredient_map[item.type][name] = i
          i = i + 1
        end
      end
    else
      break
    end
  end
end

RB.build = function(recipe_list) -- use like data:extend
  for _, recipe in pairs(recipe_list) do
    check_ingredients(recipe.ingredients, recipe.name)
  end
  data:extend(recipe_list)
end

local p_blocked = {
  type = true,
  name = true,
  results = true,
  amount = true,
  amount_min = true,
  amount_max = true,
  crafting_machine_tints = true,
}

local function prioritize(a, b)
  if a == nil then -- not 'return a or b' to handle some edge cases where the distinction between nil and false matters
    return b
  else
    return a
  end
end

local function get_op(arg)
  local o, a
  if type(arg) == "string" then
    if arg == "><" then
      o, a = "=", arg
    else
      o, a = string.match(arg, "^([%*%+~=])(.+)")
      if o then
        if o == "+" then
          if a ~= "><" then
            a = tonumber(a) or 0
          end
        elseif o == "=" then
          if a ~= "><" then
            a = tonumber(a) or 1
          end
        elseif o == "*" then
          a = tonumber(a) or 1
        end
      else
        o, a = "~", arg
      end
    end
  else
    o, a = "=", tonumber(arg) or 1
  end
  return o, a
end

local function p_merge_item_lists(base, patch)
  local base = base
  local result
  if next(patch) then
    result = {}
    local add_list, add_map
    local i, j

    local function init()
      add_list, add_map = {}, { item = {}, fluid = {} }
      i, j = 1, 1
    end

    local function clear()
      init()
    end

    local function remove_name(n, t)
      for k = 1, j - 1 do
        local row = add_list[k]
        if row and row.name == n and row.type == t then add_list[k] = nil end
      end
      add_map[t][n] = nil
    end

    local function add(n, t, a)
      if a > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount = add_list[k].amount + a
          else
            add_list[k].amount_min = add_list[k].amount_min + a
            add_list[k].amount_max = add_list[k].amount_max + a
          end
        else
          add_list[j] = { name = n, type = t, amount = a }
          add_map[t][n] = j
          j = j + 1
        end
      end
    end

    local function add2(n, t, mn, mx)
      if mn > 0 and mx > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount_min = add_list[k].amount + mn
            add_list[k].amount_max = add_list[k].amount + math.max(mn, mx)
            add_list[k].amount = nil
          else
            add_list[k].amount_min = add_list[k].amount_min + mn
            add_list[k].amount_max = math.max(add_list[k].amount_max + mx, add_list[k].amount_min)
          end
        else
          add_list[j] = { name = n, type = t, amount_min = mn, amount_max = math.max(mx, mn) }
          add_map[t][n] = j
          j = j + 1
        end
      elseif mn > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount_min = add_list[k].amount + mn
            add_list[k].amount_max = add_list[k].amount_min
            add_list[k].amount = nil
          else
            add_list[k].amount_min = add_list[k].amount_min + mn
            add_list[k].amount_max = math.max(add_list[k].amount_max, add_list[k].amount_min)
          end
        else
          add_list[j] = { name = n, type = t, amount_min = mn, amount_max = mn }
          add_map[t][n] = j
          j = j + 1
        end
      elseif mx > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount_min = add_list[k].amount
            add_list[k].amount_max = add_list[k].amount + mx
            add_list[k].amount = nil
          else
            add_list[k].amount_max = add_list[k].amount_max + mx
          end
        else
          add_list[j] = { name = n, type = t, amount_min = 0, amount_max = mx }
          add_map[t][n] = j
          j = j + 1
        end
      end
    end

    local function set(n, t, a)
      if a > 0 then
        local k = add_map[t][n]
        if k then
          add_list[k].amount = a
          add_list[k].amount_min = nil
          add_list[k].amount_max = nil
        else
          add_list[j] = { name = n, type = t, amount = a }
          add_map[t][n] = j
          j = j + 1
        end
      elseif a == 0 then
        remove_name(n, t)
      end
    end

    local function set2(n, t, mn, mx)
      if mn == 0 and mx == 0 then
        remove_name(n, t)
      elseif mn >= 0 and mx >= 0 then
        local k = add_map[t][n]
        if k then
          add_list[k].amount = nil
          add_list[k].amount_min = mn
          add_list[k].amount_max = math.max(mx, mn)
        else
          add_list[j] = { name = n, type = t, amount_min = mn, amount_max = math.max(mx, mn) }
          add_map[t][n] = j
          j = j + 1
        end
      elseif mn >= 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount_min = mn
            add_list[k].amount_max = math.max(add_list[k].amount, mn)
            add_list[k].amount = nil
          else
            add_list[k].amount_min = mn
            add_list[k].amount_max = math.max(add_list[k].amount_max, mn)
          end
        elseif mn > 0 then
          add_list[j] = { name = n, type = t, amount_min = mn, amount_max = mn }
          add_map[t][n] = j
          j = j + 1
        end
      elseif mx > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount_min = add_list[k].amount
            add_list[k].amount_max = math.max(add_list[k].amount, mx)
            add_list[k].amount = nil
          else
            add_list[k].amount_max = math.max(add_list[k].amount_min, mx)
          end
        else
          add_list[j] = { name = n, type = t, amount_min = 0, amount_max = mx }
          add_map[t][n] = j
          j = j + 1
        end
      end
    end

    local function scale(n, t, a)
      if a > 0 then
        local k = add_map[t][n]
        if k then
          if add_list[k].amount then
            add_list[k].amount = add_list[k].amount * a
          else
            add_list[k].amount_min = add_list[k].amount_min * a
            add_list[k].amount_max = add_list[k].amount_max * a
          end
        end
      elseif a == 0 then
        set(n, t, 0)
      end
    end

    local function combine(first, second)
      if has_roll(first) or has_roll(second) or first.ignored_by_stats or second.ignored_by_stats then return false end
      if not same_metadata(first, second, true) then return false end
      if first.amount and second.amount then
        local excluded = first.ignored_by_productivity or second.ignored_by_productivity
        if excluded then
          first.ignored_by_productivity = math.min(first.ignored_by_productivity or 0, first.amount)
            + math.min(second.ignored_by_productivity or 0, second.amount)
        end
        first.amount = first.amount + second.amount
        return true
      end
      -- One fixed amount can shift a range without changing the distribution.
      -- Two independent ranges cannot be represented by one uniform range.
      if (first.amount or second.amount) and not (first.ignored_by_productivity or second.ignored_by_productivity) then
        local range = first.amount and second or first
        local offset = first.amount or second.amount
        first.amount_min = range.amount_min + offset
        first.amount_max = range.amount_max + offset
        first.amount = nil
        return true
      end
      return false
    end

    local function repl(n, t, source)
      if n == source or not add_map[t][source] then return end
      local target = add_map[t][n]
      add_map[t][source] = nil
      for k = 1, j - 1 do
        local row = add_list[k]
        if row and row.type == t and row.name == source then
          row.name = n
          if target then
            local first, second = math.min(k, target), math.max(k, target)
            if combine(add_list[first], add_list[second]) then
              add_list[second] = nil
              target = first
            end
          else
            target = k
          end
          add_map[t][n] = math.min(add_map[t][n] or k, k)
        end
      end
    end

    local function adjust_secondary_atts(n, t, d)
      local l = add_map[t][n]
      if l then
        for k, v in pairs(d) do
          if k ~= 1 and k ~= 2 and not p_blocked[k] then
            add_list[l][k] = v
          end
        end
      end
    end

    init()
    for _, item in ipairs(base or {}) do
      local row = table.deepcopy(item)
      row.name, row.type, row.amount = item.name or item[1], item.type or "item", item.amount or item[2]
      row[1], row[2] = nil, nil
      add_list[j] = row
      add_map[row.type][row.name] = add_map[row.type][row.name] or j
      j = j + 1
    end
    for _, item in ipairs(patch) do
      local n, t, a, o = item.name or item[1], item.type or "item", item.amount or item[2]
      if n == "!!" then
        clear()
      else
        o, a = get_op(a)
        if o == "=" then
          if a == "><" then
            set2(n, t, item.amount_min or -1, item.amount_max or -1)
          else
            set(n, t, a)
          end
          adjust_secondary_atts(n, t, item)
        elseif o == "+" then
          if a == "><" then
            add2(n, t, item.amount_min or -1, item.amount_max or -1)
          else
            add(n, t, a)
          end
          adjust_secondary_atts(n, t, item)
        elseif o == "*" then
          scale(n, t, a)
          adjust_secondary_atts(n, t, item)
        elseif o == "~" then
          repl(n, t, a)
          adjust_secondary_atts(n, t, item)
        end
      end
    end
    for k = 1, j - 1 do
      if add_list[k] then
        result[i] = add_list[k]
        i = i + 1
      end
    end
  else
    result = base
  end
  return result
end

local function p_merge(base, patch, k)
  if k == "ingredients" then
    return p_merge_item_lists(base, patch or {})
  else
    return prioritize(patch, base)
  end
end

local function p_result_merge(target, base, patch)
  local bs = base.results
  local ps = patch.results
  if ps then
    local rs = p_merge_item_lists(bs, ps)
    if not next(rs) then
      rs[1] = { type = "item", name = "angels-void", amount = 1 }
    end
    target.results = rs
  elseif bs then
    target.results = bs
  end
end

local function p_copy(patch)
  local result = nil
  local name = patch.name
  local base = name and data.raw.recipe[name]
  if base then
    result = {
      type = "recipe",
      name = name,
    }
    p_result_merge(result, base, patch)
    -- Factorio 2.1: recipes only have categories. A patch may still give `category` (Angels API, 2.0
    -- meaning: the main category, categories[1]; the additional ones are kept) or `categories` (whole list).
    local main_category = patch.category
    patch.category = nil
    for k, v in pairs(base) do
      if not p_blocked[k] then
        result[k] = p_merge(base[k], patch[k], k)
        patch[k] = nil
      end
    end
    for k, v in pairs(patch) do
      if not p_blocked[k] then
        result[k] = patch[k]
      end
    end
    if main_category then
      local list = { main_category }
      for i, other in ipairs(result.categories or {}) do
        if i > 1 and other ~= main_category then
          table.insert(list, other)
        end
      end
      result.categories = list
    end
  end
  return result
end

RB.patch = function(recipe_patch_list)
  local recipe_list = {}
  local i = 1
  for _, patch in pairs(recipe_patch_list) do
    local recipe = p_copy(patch)
    if recipe then
      recipe_list[i] = recipe
      i = i + 1
    end
  end
  if i > 1 then
    RB.build(recipe_list)
  end
end

return RB
