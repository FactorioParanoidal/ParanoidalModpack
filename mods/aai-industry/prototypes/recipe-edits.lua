local M = {}
local function prototype(value)
  if type(value) == "string" then return data.raw.recipe[value] end
  return value
end
local function matches(row, name, kind)
  return (row.name or row[1]) == name and (not kind or (row.type or "item") == kind)
end
local function valid_amount(amount, kind)
  return type(amount) == "number" and amount > 0 and amount < math.huge
    and (kind == "fluid" or (amount <= 65535 and amount % 1 == 0))
end
local function input(row, name, amount, kind)
  local copy = row and table.deepcopy(row) or {}
  local old = copy.amount or copy[2]
  if copy.ignored_by_stats then
    copy.ignored_by_stats = copy.ignored_by_stats == old and amount or math.min(copy.ignored_by_stats, amount)
  end
  copy.type, copy.name, copy.amount = kind, name, amount
  copy[1], copy[2] = nil, nil
  return copy
end

-- Merge only compatible constraints. In particular a second port or a
-- different fluid temperature cannot be represented by the same input row.
local function append(rows, by_type, part)
  local map = by_type[part.type]
  if not map or type(part.name) ~= "string" or part.name == "" or not valid_amount(part.amount, part.type) then return false end
  local existing = map[part.name]
  if not existing then
    rows[#rows + 1], map[part.name] = part, part
    return true
  end
  for key, value in pairs(part) do
    if key ~= "amount" and key ~= "ignored_by_stats" and existing[key] ~= value then
      if type(value) ~= "table" or type(existing[key]) ~= "table" or not table.compare(value, existing[key]) then return false end
    end
  end
  for key in pairs(existing) do
    if key ~= "ignored_by_stats" and part[key] == nil then return false end
  end
  local count = existing.amount + part.amount
  if not valid_amount(count, part.type) then return false end
  existing.amount = count
  if existing.ignored_by_stats or part.ignored_by_stats then
    existing.ignored_by_stats = (existing.ignored_by_stats or 0) + (part.ignored_by_stats or 0)
  end
  return true
end

-- Build on detached rows. A failed fold never publishes half a bill.
local function rewrite(recipe, change, extra)
  local rows, index = {}, {item = {}, fluid = {}}
  for _, row in ipairs(recipe.ingredients) do
    local name, amount, kind = row.name or row[1], row.amount or row[2], row.type or "item"
    if not (name and index[kind] and valid_amount(amount, kind)) then return false end
    if row.ignored_by_stats ~= nil and type(row.ignored_by_stats) ~= "number" then return false end
    local part = input(row, name, amount, kind)
    if change then part = change(part) end
    if part and not append(rows, index, part) then return false end
  end
  if extra and not append(rows, index, extra) then return false end
  recipe.ingredients = rows
  return true
end

function M.merge_ingredients(value)
  local recipe = prototype(value)
  if recipe and recipe.ingredients then return rewrite(recipe) end
end

function M.remove_ingredient_sub(recipe, name, kind)
  if not (recipe and recipe.ingredients) then return end
  local kept = {}
  for _, row in ipairs(recipe.ingredients) do
    if not matches(row, name, kind or "item") then kept[#kept + 1] = row end
  end
  if #kept ~= #recipe.ingredients then recipe.ingredients = kept end
end
function M.remove_ingredient(recipe, name, kind)
  M.remove_ingredient_sub(prototype(recipe), name, kind)
end

function M.replace_or_add_ingredient_sub(recipe, old, new, amount, is_fluid)
  if not (recipe and recipe.ingredients) then return end
  local kind = is_fluid and "fluid" or "item"
  if not valid_amount(amount, kind) or type(new) ~= "string" or new == "" then return false end
  if old then
    for _, row in ipairs(recipe.ingredients) do
      if matches(row, old, kind) then
        local replaced = false
        return rewrite(recipe, function(part)
          if not matches(part, old, kind) then return part end
          if replaced then return nil end
          replaced = true
          return input(part, new, amount, kind)
        end)
      end
    end
  end
  -- A nil old ID means add, not set. A second request for the same part
  -- contributes to the total instead of appending an illegal duplicate.
  return rewrite(recipe, nil, input(nil, new, amount, kind))
end
function M.replace_or_add_ingredient(recipe, old, new, amount, is_fluid)
  return M.replace_or_add_ingredient_sub(prototype(recipe), old, new, amount, is_fluid)
end

function M.recipe_set_result_count(name, count, product)
  local recipe = prototype(name)
  local results = recipe and recipe.results
  if not (results and results[1]) then return false end
  local index = 1
  if product then
    index = nil
    for i, row in ipairs(results) do
      if matches(row, product, "item") then
        if index then return false end -- independent rolls have no single yield
        index = i
      end
    end
    if not index then return false end
  end
  local original = results[index]
  local kind = original.type or "item"
  if (kind ~= "item" and kind ~= "fluid") or not valid_amount(count, kind) then return false end
  local copy = table.deepcopy(results)
  local row = copy[index]
  row.name, row.type, row.amount = row.name or row[1], kind, count
  row[1], row[2], row.amount_min, row.amount_max = nil, nil, nil, nil
  recipe.results = copy
  return true
end

-- AAI deliberately replaces the primary category. Secondary, mod-supplied
-- machine routes survive, but the new primary must not occur twice.
function M.set_primary_category(recipe, category)
  if not recipe then return end
  local list, seen = {category}, {[category] = true}
  for i, current in ipairs(recipe.categories or {}) do
    if i > 1 and not seen[current] then
      list[#list + 1], seen[current] = current, true
    end
  end
  recipe.categories = list
end
function M.recipe_set_time(name, seconds)
  local recipe = data.raw.recipe[name]
  if recipe then recipe.energy_required = seconds end
end
function M.recipe_multiply_time(name, multiplier)
  local recipe = data.raw.recipe[name]
  if recipe then recipe.energy_required = (recipe.energy_required or 0.5) * multiplier end
end
function M.is_ingredient_used(name, kind)
  for _, recipe in pairs(data.raw.recipe) do
    for _, row in ipairs(recipe.ingredients or {}) do
      if matches(row, name, kind) then return true end
    end
  end
  return false
end
function M.recipe_has_result(recipe, result, kind)
  for _, row in ipairs(recipe.results or {}) do
    if matches(row, result, kind) then return true end
  end
end
function M.find_recipes_with_result(result, kind)
  local recipes = {}
  for _, recipe in pairs(data.raw.recipe) do
    if M.recipe_has_result(recipe, result, kind) then recipes[#recipes + 1] = recipe.name end
  end
  return recipes
end

-- A map is a simultaneous substitution, not an iteration-order-dependent
-- cascade. The optional kind restricts it to items or to fluids.
function M.find_and_replace_ingredients(replacements, kind)
  local function substitute(part)
    if not kind or part.type == kind then part.name = replacements[part.name] or part.name end
    return part
  end
  for _, recipe in pairs(data.raw.recipe) do
    for _, row in ipairs(recipe.ingredients or {}) do
      if (not kind or (row.type or "item") == kind) and replacements[row.name or row[1]] then
        rewrite(recipe, substitute)
        break
      end
    end
  end
end
return M
