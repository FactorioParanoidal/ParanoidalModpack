bobmods.lib.recipe = bobmods.lib.recipe or {}
local api, item = bobmods.lib.recipe, bobmods.lib.item

local function get_recipe(name)
  local recipe = type(name) == "string" and data.raw.recipe[name]
  if recipe then return recipe end
  log(debug.traceback())
  bobmods.lib.error.recipe(name)
end

-- Duplicate inputs are illegal. Merge only if a single row can describe them.
-- Work on a private copy so a conflicting constraint leaves the recipe intact.
local function combine_inputs(left, right)
  if left.type ~= right.type or type(left.amount) ~= "number" then return nil end
  local combined = table.deepcopy(left)
  for key, value in pairs(right) do
    if key ~= "amount" and key ~= "ignored_by_stats" then
      local previous = combined[key]
      if previous == nil then
        combined[key] = value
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
  if left.ignored_by_stats or right.ignored_by_stats then
    combined.ignored_by_stats = (left.ignored_by_stats or 0) + (right.ignored_by_stats or 0)
  end
  return combined
end

local function put_input(list, row, operation)
  for i, current in ipairs(list) do
    if type(current) == "table" and current.name == row.name and current.type == row.type then
      if operation == "set" then
        list[i] = row
      elseif operation == "add" then
        local combined = combine_inputs(current, row)
        if not combined then return false end
        list[i] = combined
      end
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

local function replace_input(list, old, new, kind)
  if not list then return false end
  local source, first, duplicates
  for i, row in ipairs(list) do
    if type(row) == "table" and row.name == old then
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
  if old == new then return true end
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
    if type(row) == "table" and row.type == kind and row.name == new then
      local combined = combine_inputs(row, source)
      if not combined then return false end
      list[i] = combined
      item.remove(list, old)
      return true
    end
  end
  list[first] = source
  if duplicates then item.remove(list, old) end
  return true
end

function api.replace_ingredient(name, old, new)
  local recipe = get_recipe(name)
  if not recipe or type(old) ~= "string" or type(new) ~= "string" then
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
    return false
  end
  local kind = item.get_basic_type(new)
  if not kind then return false end
  return replace_input(recipe.ingredients, old, new, kind)
end

function api.replace_ingredient_in_all(old, new)
  local kind = type(new) == "string" and item.get_basic_type(new)
  if type(old) ~= "string" or not kind then
    log(debug.traceback())
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
    return
  end
  for _, recipe in pairs(data.raw.recipe) do replace_input(recipe.ingredients, old, new, kind) end
end

function api.remove_ingredient(name, ingredient)
  local recipe = get_recipe(name)
  if recipe and recipe.ingredients then item.remove(recipe.ingredients, ingredient) end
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
  recipe.ingredients = recipe.ingredients or {}
  return put_input(recipe.ingredients, row, operation)
end

function api.add_new_ingredient(name, input) return change_input(name, input, "new") end
function api.add_ingredient(name, input) return change_input(name, input, "add") end
function api.set_ingredient(name, input) return change_input(name, input, "set") end

function api.add_ingredients(name, inputs)
  local recipe = get_recipe(name)
  if not recipe or type(inputs) ~= "table" then return end
  for _, input in ipairs(inputs) do api.add_ingredient(name, input) end
end

function api.set_ingredients(name, inputs)
  local recipe = get_recipe(name)
  if not recipe or type(inputs) ~= "table" then return end
  local list = {}
  for _, input in ipairs(inputs) do
    local row = item.ingredient(input)
    if not row or not put_input(list, row, "add") then return false end
  end
  recipe.ingredients = list
  return true
end

local function change_product(name, input, operation)
  local recipe = get_recipe(name)
  if not recipe then return end
  local results = recipe.results or {}
  operation(results, input)
  if results[1] then recipe.results = results end
end

function api.add_result(name, input) change_product(name, input, item.add) end
function api.set_result(name, input) change_product(name, input, item.set) end
function api.remove_result(name, product)
  local recipe = get_recipe(name)
  if recipe and recipe.results then item.remove(recipe.results, product) end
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
  for i, row in ipairs(list) do
    local valid = item.ingredient_shape(row)
    local seen = valid and (row.type == "fluid" and fluids or items)
    if not valid or seen[row.name] == stamp then
      if valid then
        log("Duplicate ingredient " .. row.name .. " found on recipe " .. recipe.name .. ".")
      else
        item.ingredient(row) -- retain the detailed shape and field diagnostics
        log("Invalid item found on recipe " .. recipe.name .. ".")
      end
      if not rebuilt then
        rebuilt = {}
        for j = 1, i - 1 do rebuilt[j] = item.ingredient_simple(list[j]) end
      end
    else
      seen[row.name] = stamp
      if rebuilt then rebuilt[#rebuilt + 1] = item.ingredient_simple(row) end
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
  local list = { category }
  for i, other in ipairs(recipe.categories or {}) do
    if i > 1 and other ~= category then list[#list + 1] = other end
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
    recipe.categories = recipe.categories or { "crafting" }
    bobmods.lib.safe_insert(recipe.categories, category)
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

local function refresh(target, source, name, replace_icon)
  local count = 0
  for _, result in ipairs(source.results or {}) do
    if result.type == "item" and result.name == name then
      local amount = result.amount or (result.amount_min == result.amount_max and result.amount_min)
      if type(amount) ~= "number" or amount <= 0 or (result.independent_probability or result.probability or 1) ~= 1
          or result.shared_probability or (result.extra_count_fraction or 0) ~= 0 then
        log("No fixed positive output count for recycling " .. name)
        return
      end
      count = count + amount
    end
  end
  if count == 0 then
    log("No output " .. name .. " in recycling source " .. source.name)
    return
  end
  local results = {}
  for _, input in ipairs(source.ingredients or {}) do
    if input.type == "item" then
      local exact = input.amount / count / 4
      local amount = math.floor(exact)
      results[#results + 1] = {type = "item", name = input.name, amount = amount, extra_count_fraction = exact - amount}
    end
  end
  target.energy_required = math.max((source.energy_required or 0.5) / 16 / count, 0.0011)
  target.results = results
  if replace_icon then
    local prototype = item.find_item(name)
    if prototype then set_recycling_icons(target, prototype) end
  end
end

function api.update_recycling_recipe_single(name, replace_icon)
  local source = get_recipe(name)
  if not source then return end
  local target = get_recipe(name .. "-recycling")
  if target then refresh(target, source, name, replace_icon) end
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
