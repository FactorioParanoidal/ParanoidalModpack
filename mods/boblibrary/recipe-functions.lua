bobmods.lib.recipe = bobmods.lib.recipe or {}
local api, item = bobmods.lib.recipe, bobmods.lib.item
local private_list = require("private-list")

local function get_recipe(name)
  local recipe = type(name) == "string" and data.raw.recipe[name]
  if recipe then return recipe end
  log(debug.traceback())
  bobmods.lib.error.recipe(name)
end

-- Duplicate inputs are illegal. Merge only if a single row can describe them.
-- Work on a private copy so a conflicting constraint leaves the recipe intact.
local function combine_inputs(left, right)
  if left.type ~= right.type or type(left.amount) ~= "number" or type(right.amount) ~= "number" then return nil end
  local combined = table.deepcopy(left)
  for key, value in pairs(right) do
    if key ~= "amount" and key ~= "ignored_by_stats" then
      local previous = combined[key]
      if previous == nil then
        combined[key] = type(value) == "table" and table.deepcopy(value) or value
      elseif previous ~= value and not (type(previous) == "table" and type(value) == "table" and table.compare(previous, value)) then
        log("Conflicting ingredient " .. key .. " for " .. right.name)
        return nil
      end
    end
  end
  if combined.temperature and (combined.minimum_temperature or combined.maximum_temperature)
      or combined.minimum_temperature and combined.maximum_temperature and combined.minimum_temperature > combined.maximum_temperature then
    log("Conflicting temperature constraints for " .. right.name)
    return nil
  end
  combined.amount = left.amount + right.amount
  if left.type == "item" and combined.amount > 65535 then return nil end
  if left.ignored_by_stats or right.ignored_by_stats then
    combined.ignored_by_stats = (left.ignored_by_stats or 0) + (right.ignored_by_stats or 0)
    if left.type == "item" and combined.ignored_by_stats > 65535 then return nil end
  end
  return combined
end

-- Bare quantity changes must not erase a fluid temperature, port, or the
-- statistics exclusion of a returned catalyst. An explicit spec still replaces
-- the entire row, as does set_ingredients when rebuilding the complete bill.
local function with_amount(current, row)
  for key in pairs(row) do
    if key ~= "name" and key ~= "type" and key ~= "amount" then return row end
  end
  local copy = table.deepcopy(current)
  if copy.ignored_by_stats then
    copy.ignored_by_stats = copy.ignored_by_stats == copy.amount and row.amount or math.min(copy.ignored_by_stats, row.amount)
  end
  copy.amount = row.amount
  return copy
end

local function put_input(list, row, operation)
  for i, current in ipairs(list) do
    if type(current) == "table" and (current.name or current[1]) == row.name and (current.type or "item") == row.type then
      if not current.name or not current.type or not current.amount then
        current = item.ingredient_simple(current)
        if not current then return false end
      elseif operation == "new" then
        return true
      end
      if operation == "set" then
        current = with_amount(current, row)
      elseif operation == "add" then
        current = combine_inputs(current, row)
        if not current then return false end
      end
      list[i] = current
      return true
    end
  end
  list[#list + 1] = row
  return true
end

local function convert_amount(amount, target)
  if target == "item" then return math.ceil(amount / 10) end
  return amount * 10
end

-- A batch already owns its list. Single and global edits detach only on
-- success; ingredient_simple also isolates each row before we modify it.
local function replace_input(list, old, new, kind, source_kind, owned)
  if not list then return false end
  local source, first, duplicates
  for i, row in ipairs(list) do
    if type(row) == "table" and (row.name or row[1]) == old and (not source_kind or (row.type or "item") == source_kind) then
      local input = item.ingredient_simple(row)
      if not input then return false end
      if source then
        if source.type ~= input.type then return false end
        source = combine_inputs(source, input)
        if not source then return false end
        duplicates = true
      else
        first, source = i, input
      end
    end
  end
  if not source or source.amount <= 0 then return false end
  if old == new then return list end
  -- A same-named fluid must not divert an item into another namespace.
  if kind ~= source.type and item.exists(source.type, new) then kind = source.type end
  if source.type ~= kind then
    local ignored = source.ignored_by_stats
    source = {
      type = kind, amount = convert_amount(source.amount, kind),
      ignored_by_stats = ignored and convert_amount(ignored, kind) or nil,
    }
  end
  source.name = new
  for i, row in ipairs(list) do
    if type(row) == "table" and (row.type or "item") == kind and (row.name or row[1]) == new then
      local destination = item.ingredient_simple(row)
      source = destination and combine_inputs(destination, source)
      if not source then return false end
      -- Keep the destination's position and remove all original inputs.
      first, duplicates = i, true
      break
    end
  end
  local changed = owned and list or private_list(list)
  changed[first] = source
  if duplicates then item.remove(changed, old, source_kind) end
  return changed
end

function api.replace_ingredient(name, old, new, source_kind)
  local recipe = get_recipe(name)
  if not recipe or type(old) ~= "string" or type(new) ~= "string" then
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
    return false
  end
  local kind = source_kind or item.get_basic_type(new)
  if not kind or (source_kind and not item.exists(kind, new)) then return false end
  local list = replace_input(recipe.ingredients, old, new, kind, source_kind)
  if not list then return false end
  if list ~= recipe.ingredients then recipe.ingredients = list end
  return true
end

-- Global substitutions may be followed by retirement of the old material.
-- Prepare every affected bill first; do not hide an ingredient still used by
-- a conflicting bill. An owner may exclude named recipes it handles itself.
function api.replace_ingredient_in_all(old, new, source_kind, excluded)
  local kind = type(new) == "string" and (source_kind or item.get_basic_type(new))
  if type(old) ~= "string" or not kind or (source_kind and not item.exists(kind, new)) then
    log(debug.traceback())
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
    return false
  end
  local changed = {}
  for name, recipe in pairs(data.raw.recipe) do
    if recipe.ingredients and not (excluded and excluded[name]) then
      for _, row in ipairs(recipe.ingredients) do
        if (row.name or row[1]) == old and (not source_kind or (row.type or "item") == source_kind) then
          local list = replace_input(recipe.ingredients, old, new, kind, source_kind)
          if not list then return false, name end
          changed[recipe] = list
          break
        end
      end
    end
  end
  for recipe, list in pairs(changed) do recipe.ingredients = list end
  return true
end

function api.remove_ingredient(name, ingredient, kind)
  local recipe = get_recipe(name)
  if recipe and recipe.ingredients then
    local list = private_list(recipe.ingredients)
    item.remove(list, ingredient, kind)
    recipe.ingredients = list
  end
end

function api.clear_ingredients(name)
  local recipe = get_recipe(name)
  if recipe and recipe.ingredients then recipe.ingredients = {} end
end

local function change_input(name, input, operation)
  local recipe = get_recipe(name)
  if not recipe then return end
  local row = item.ingredient(input)
  if not row then return end
  local list = private_list(recipe.ingredients)
  if not put_input(list, row, operation) then return false end
  recipe.ingredients = list
  return true
end

function api.add_new_ingredient(name, input) return change_input(name, input, "new") end
function api.add_ingredient(name, input) return change_input(name, input, "add") end
function api.set_ingredient(name, input) return change_input(name, input, "set") end

function api.add_ingredients(name, inputs)
  local recipe = get_recipe(name)
  if not recipe or type(inputs) ~= "table" then return false end
  local list = private_list(recipe.ingredients)
  for _, input in ipairs(inputs) do
    local row = item.ingredient(input)
    if not row or not put_input(list, row, "add") then return false end
  end
  recipe.ingredients = list
  return true
end

-- Stage a related group of changes on a private bill. Reuse the same input
-- merger and amount rules as the public single-row operations. A caller may
-- prepare several dependent recipes before assigning any ingredients.
function api.prepare_changes(recipe, changes)
  if not recipe or type(changes) ~= "table" then return end
  local list = private_list(recipe.ingredients)
  for _, op in ipairs(changes) do
    local action, value = op[1], op[2]
    if action == "replace" then
      local kind = op[4] or "item"
      if not item.exists(kind, op[3]) or not replace_input(list, value, op[3], kind, kind, true) then return end
    elseif action == "remove" then
      item.remove(list, value, op[3] or "item")
    elseif action == "set" or action == "add" or action == "new" then
      local row = item.ingredient(value)
      if not row or not put_input(list, row, action) then return end
    else return end
  end
  return list
end

-- A whole material family can be retired only after all of its bills are
-- representable. Allow the caller to prepare several lists before publishing.
function api.prepare_ingredients(inputs)
  if type(inputs) ~= "table" then return end
  local list = {}
  for _, input in ipairs(inputs) do
    local row = item.ingredient(input)
    if not row or not put_input(list, row, "add") then return false end
  end
  return list
end

function api.set_ingredients(name, inputs)
  local recipe = get_recipe(name)
  if not recipe then return end
  local list = api.prepare_ingredients(inputs)
  if not list then return list end
  recipe.ingredients = list
  return true
end

-- A batch size edit is not set_result: unrelated products keep their slots,
-- and a random or split output has no single quantity we can safely resize.
function api.prepare_fixed_yield(recipe, name, amount, kind)
  kind = kind or "item"
  if not recipe or type(name) ~= "string" or type(amount) ~= "number" or not (amount > 0 and amount < math.huge)
      or (kind ~= "item" and kind ~= "fluid") or (kind == "item" and (amount % 1 ~= 0 or amount > 65535)) then return end
  local found
  for i, row in ipairs(recipe.results or {}) do
    if (row.type or "item") == kind and (row.name or row[1]) == name then
      local shared = row.shared_probability
      if found or type(row.amount or row[2]) ~= "number" or row.amount_min or row.amount_max
          or (row.independent_probability or 1) ~= 1 or (row.probability or 1) ~= 1
          or (shared and (shared.min ~= 0 or shared.max ~= 1)) or (row.extra_count_fraction or 0) ~= 0 then return end
      found = i
    end
  end
  if not found then return end
  local list = private_list(recipe.results)
  local row = table.deepcopy(list[found])
  row.type, row.name, row.amount = kind, name, amount
  row[1], row[2] = nil, nil
  list[found] = row
  return list
end

local function change_product(name, input, operation)
  local recipe = get_recipe(name)
  if not recipe then return end
  local results = private_list(recipe.results)
  operation(results, input)
  if results[1] then recipe.results = results end
end

-- Rename products without removing and recreating them. Duplicate outputs
-- may express different probabilities, temperatures, ports or quality rules.
function api.replace_product(name, kind, old, new)
  local recipe = get_recipe(name)
  if not recipe or not recipe.results or old == new or not item.exists(kind, new) then return false end
  local results
  for i, row in ipairs(recipe.results) do
    if (row.type or "item") == kind and (row.name or row[1]) == old then
      results = results or private_list(recipe.results)
      local copy = private_list(row)
      copy.name, copy.type, copy.amount = new, kind, row.amount or row[2]
      copy[1], copy[2] = nil, nil
      results[i] = copy
    end
  end
  if not results then return false end
  recipe.results = results
  if recipe.main_product == old then recipe.main_product = new end
  return true
end

function api.add_result(name, input) change_product(name, input, item.add) end
function api.set_result(name, input) change_product(name, input, item.set) end
function api.remove_result(name, product, kind)
  local recipe = get_recipe(name)
  if recipe and recipe.results then
    local list = private_list(recipe.results)
    item.remove(list, product, kind)
    recipe.results = list
  end
end

function api.enabled(name, enabled)
  local recipe = get_recipe(name)
  if type(enabled) ~= "boolean" then
    log("Variable Bool is missing or not of type Boolean")
  elseif recipe then
    recipe.enabled = enabled
  end
end

function api.hide(name)
  local recipe = get_recipe(name)
  if recipe then recipe.hidden, recipe.enabled = true, false end
end

function api.set_energy_required(name, time)
  local recipe = get_recipe(name)
  if recipe and type(time) == "number" and time > 0 then recipe.energy_required = time end
end

-- Valid recipes need neither a list nor normalized copies. When the first bad
-- row appears, copy the valid prefix once. First valid occurrence still wins.
local function cleanup(recipe, items, fluids, stamp)
  local list = recipe.ingredients
  local rebuilt
  for i, original in ipairs(list) do
    local row = original
    if not item.ingredient_shape(row) or row[1] ~= nil or row[2] ~= nil then
      row = item.ingredient_simple(row)
    end
    local seen = row and (row.type == "fluid" and fluids or items)
    local duplicate = row and seen[row.name] == stamp
    if not rebuilt and (row ~= original or not row or duplicate) then
      rebuilt = {}
      for j = 1, i - 1 do rebuilt[j] = list[j] end
    end
    if not row then
      log("Invalid item found on recipe " .. recipe.name .. ".")
    elseif duplicate then
      log("Duplicate ingredient " .. row.name .. " found on recipe " .. recipe.name .. ".")
    else
      seen[row.name] = stamp
      if rebuilt then rebuilt[#rebuilt + 1] = row end
    end
  end
  if rebuilt then recipe.ingredients = rebuilt end
end

function api.ingredients_cleanup()
  log("Running recipe ingredients cleanup...")
  local items, fluids, stamp = {}, {}, 0
  for _, recipe in pairs(data.raw.recipe) do
    if recipe.ingredients and recipe.ingredients[1] then
      stamp = stamp + 1
      cleanup(recipe, items, fluids, stamp)
    end
  end
end

function api.set_subgroup(name, subgroup)
  local recipe = get_recipe(name)
  if recipe and type(subgroup) == "string" then recipe.subgroup = subgroup end
end

-- In 2.1 the first entry is the main category, the rest are additional.
function api.get_category(recipe)
  return recipe.categories and recipe.categories[1] or "crafting"
end

function api.set_main_category(recipe, category)
  local list, seen = { category }, { [category] = true }
  for i, other in ipairs(recipe.categories or {}) do
    if i > 1 and not seen[other] then
      list[#list + 1] = other
      seen[other] = true
    end
  end
  recipe.categories = list
end

function api.set_category(name, category)
  local recipe = get_recipe(name)
  if recipe and type(category) == "string" then api.set_main_category(recipe, category) end
end

function api.allow_productivity(name)
  local recipe = get_recipe(name)
  if recipe then recipe.allow_productivity = true end
end

function api.disallow_productivity(name)
  local recipe = get_recipe(name)
  if recipe then recipe.allow_productivity = false end
end

function api.add_additional_category(name, category)
  local recipe = data.raw.recipe[name]
  if recipe and data.raw["recipe-category"][category] then
    local list = recipe.categories
    if not list then
      if category ~= "crafting" then recipe.categories = { "crafting", category } end
      return
    end
    for _, existing in ipairs(list) do if existing == category then return end end
    local categories = private_list(list)
    categories[#categories + 1] = category
    recipe.categories = categories
  end
end

if not mods["recycler"] then
  local function unavailable()
    log(debug.traceback())
    log("Cannot update recycling recipes without Recycler.")
  end
  api.update_recycling_recipe_icon = unavailable
  api.update_recycling_recipe_single = unavailable
  api.update_recycling_recipe = unavailable
  api.update_recycling_recipe_to_self_recipe = unavailable
  api.update_recycling_recipe_from_recipe = unavailable
  return
end

local function set_recycling_icons(target, prototype)
  local layers = prototype.icons
  if not layers then
    if not prototype.icon then return end
    layers = { {icon = prototype.icon, icon_size = prototype.icon_size} }
  end
  local default_size = defines.constant.default_icon_size
  local icons = { { icon = "__recycler__/graphics/icons/recycling.png" } }
  for _, layer in ipairs(layers) do
    local icon = table.deepcopy(layer)
    icon.scale = (icon.scale or 0.5 * default_size / (icon.icon_size or default_size)) * 0.8
    icon.shift = util.mul_shift(icon.shift, 0.8)
    icons[#icons + 1] = icon
  end
  icons[#icons + 1] = { icon = "__recycler__/graphics/icons/recycling-top.png" }
  target.icon, target.icons = nil, icons
end

function api.update_recycling_recipe_icon(name, path, size)
  local target = get_recipe(name)
  if type(path) ~= "string" then log("Invalid icon input"); return end
  if target then set_recycling_icons(target, { icon = path, icon_size = size }) end
end

-- A suffix alone does not establish ownership. In particular a mixed
-- hand-crafting / recycling recipe must keep its own inputs and yield.
local function reverse_pair(target, name)
  local categories, inputs = target.categories, target.ingredients
  if not (categories and categories[1] == "recycling" and inputs and #inputs == 1) then return false end
  for _, category in ipairs(categories) do if category ~= "recycling" then return false end end
  local row = inputs[1]
  return (row.type or "item") == "item" and (row.name or row[1]) == name and (row.amount or row[2]) == 1
end

local function refresh(target, source, name, replace_icon)
  if not reverse_pair(target, name) or source == target then return end
  for _, category in ipairs(source.categories or {}) do
    if category == "recycling" or category == "recycling-or-hand-crafting" then return end
  end
  local count = 0
  for _, result in ipairs(source.results or {}) do
    if (result.type or "item") == "item" then
      if (result.name or result[1]) ~= name then return end -- never reverse a co-product as the entire bill
      local amount = result.amount or result[2] or (result.amount_min == result.amount_max and result.amount_min)
      local shared = result.shared_probability
      if type(amount) ~= "number" or amount <= 0 or (result.independent_probability or 1) ~= 1
          or (result.probability or 1) ~= 1 or (shared and (shared.min ~= 0 or shared.max ~= 1))
          or (result.extra_count_fraction or 0) ~= 0 then
        log("No fixed positive output count for recycling " .. name)
        return
      end
      count = count + amount
    end
  end
  if count == 0 then return end
  local results = {}
  for _, input in ipairs(source.ingredients or {}) do
    if (input.type or "item") == "item" then
      local id, amount = input.name or input[1], input.amount or input[2]
      local multiplier = input.result_count or 1
      if id == name or not item.find_item(id) or type(amount) ~= "number"
          or amount <= 0 or type(multiplier) ~= "number" or multiplier <= 0 then return end
      local divisor = 4 * count * multiplier
      results[#results + 1] = {
        type = "item", name = id, amount = math.floor(amount / divisor),
        extra_count_fraction = (amount % divisor) / divisor,
      }
    end
  end
  -- A fluid-only source must not empty a working self-recycling recipe.
  if not results[1] then return end
  target.energy_required = math.max((source.energy_required or 0.5) / 16 / count, 0.0011)
  target.results = results
  if replace_icon then
    local prototype = item.find_item(name)
    if prototype then set_recycling_icons(target, prototype) end
  end
end

function api.update_recycling_recipe_single(name, replace_icon)
  -- Optional tiers may not exist and Recycler may deliberately omit a
  -- reverse recipe. This API updates existing pairs; it must not create one.
  if type(name) ~= "string" then bobmods.lib.error.recipe(name); return end
  local source, target = data.raw.recipe[name], data.raw.recipe[name .. "-recycling"]
  if source and target then refresh(target, source, name, replace_icon) end
end

function api.update_recycling_recipe(names)
  if type(names) == "string" then
    api.update_recycling_recipe_single(names, true)
  elseif type(names) == "table" then
    for _, name in pairs(names) do api.update_recycling_recipe_single(name, true) end
  end
end

function api.update_recycling_recipe_from_recipe(name, desired, replace_icon)
  local target = get_recipe(name)
  if not target then return end
  local product = name:match("^(.+)%-recycling$")
  if not product then log("Not a recycling recipe: " .. name); return end
  local source = get_recipe(desired)
  if source then refresh(target, source, product, replace_icon) end
end
