thxbob.lib.recipe = thxbob.lib.recipe or {}
local recipe, item = thxbob.lib.recipe, thxbob.lib.item

local function get(name)
  local prototype = type(name) == "string" and data.raw.recipe[name]
  if prototype then return prototype end
  log(debug.traceback())
  thxbob.lib.error.recipe(name)
end

-- A recipe may have several products with the same ID but only one input of
-- each type and name. Do not copy product-only fields onto an input.
local function put(list, row, op)
  for i, current in ipairs(list) do
    if type(current) == "table" and current.name == row.name and current.type == row.type then
      if op == "new" then return true end
      if op == "set" then list[i] = row; return true end
      if type(current.amount) ~= "number" then return false end
      local combined = table.deepcopy(current)
      for key, value in pairs(row) do
        if key ~= "amount" and key ~= "ignored_by_stats" then
          local prior = combined[key]
          if prior == nil then
            combined[key] = value
          elseif prior ~= value and not (type(prior) == "table" and type(value) == "table" and table.compare(prior, value)) then
            log("Conflicting ingredient " .. key .. " for " .. row.name)
            return false
          end
        end
      end
      if combined.temperature and (combined.minimum_temperature or combined.maximum_temperature)
        or combined.minimum_temperature and combined.maximum_temperature and combined.minimum_temperature > combined.maximum_temperature then
        log("Conflicting temperature constraints for " .. row.name)
        return false
      end
      combined.amount = current.amount + row.amount
      if current.ignored_by_stats or row.ignored_by_stats then
        combined.ignored_by_stats = (current.ignored_by_stats or 0) + (row.ignored_by_stats or 0)
      end
      list[i] = combined
      return true
    end
  end
  list[#list + 1] = row
  return true
end

local function converted(amount, kind)
  if kind == "fluid" then return amount * 10 end
  return math.ceil(amount / 10)
end

local function replace(list, old, new, kind)
  if not list then return false end
  local pending = {}
  for _, row in ipairs(list) do
    if type(row) == "table" and row.name == old then
      local input = item.ingredient_simple(row)
      if not input or not put(pending, input, "add") then return false end
    end
  end
  if #pending ~= 1 or pending[1].amount <= 0 then return false end
  if old == new then return true end
  local row = pending[1]
  if row.type ~= kind and item.exists(row.type, new) then kind = row.type end
  if row.type ~= kind then
    row = { type = kind, amount = converted(row.amount, kind),
      ignored_by_stats = row.ignored_by_stats and converted(row.ignored_by_stats, kind) or nil }
  end
  row.name = new
  if not put(list, row, "add") then return false end
  item.remove(list, old)
  return true
end

function recipe.replace_ingredient(name, old, new)
  local prototype = get(name)
  local kind = item.get_basic_type(new)
  if not prototype or type(old) ~= "string" or not kind then return false end
  return replace(prototype.ingredients, old, new, kind)
end

function recipe.replace_ingredient_in_all(old, new)
  local kind = item.get_basic_type(new)
  if not kind or type(old) ~= "string" then
    thxbob.lib.error.item(old)
    thxbob.lib.error.item(new)
    return
  end
  for _, prototype in pairs(data.raw.recipe) do replace(prototype.ingredients, old, new, kind) end
end

function recipe.remove_ingredient(name, input)
  local prototype = get(name)
  if prototype and prototype.ingredients then item.remove(prototype.ingredients, input) end
end

function recipe.clear_ingredients(name)
  local prototype = get(name)
  if prototype and prototype.ingredients then prototype.ingredients = {} end
end

local function change_input(name, input, operation)
  local prototype = get(name)
  if not prototype then return end
  local row = item.ingredient(input)
  if not row then return end
  prototype.ingredients = prototype.ingredients or {}
  return put(prototype.ingredients, row, operation)
end

function recipe.add_ingredient(name, input) return change_input(name, input, "add") end
function recipe.add_new_ingredient(name, input) return change_input(name, input, "new") end
function recipe.set_ingredient(name, input) return change_input(name, input, "set") end

function recipe.add_ingredients(name, inputs)
  if type(inputs) ~= "table" then return end
  for _, input in ipairs(inputs) do recipe.add_ingredient(name, input) end
end

function recipe.set_ingredients(name, inputs)
  local prototype = get(name)
  if not prototype or type(inputs) ~= "table" then return end
  local list = {}
  for _, input in ipairs(inputs) do
    local row = item.ingredient(input)
    if not row or not put(list, row, "add") then return false end
  end
  prototype.ingredients = list
  return true
end

local function change_result(name, input, operation)
  local prototype = get(name)
  if not prototype then return end
  local list = prototype.results or {}
  operation(list, input)
  if list[1] then prototype.results = list end
end

function recipe.add_result(name, input) change_result(name, input, item.add) end
function recipe.set_result(name, input) change_result(name, input, item.set) end
function recipe.remove_result(name, product)
  local prototype = get(name)
  if prototype and prototype.results then item.remove(prototype.results, product) end
end

function recipe.enabled(name, enabled)
  local prototype = get(name)
  if prototype and type(enabled) == "boolean" then prototype.enabled = enabled end
end

function recipe.hide(name)
  local prototype = get(name)
  if prototype then prototype.hidden, prototype.enabled = true, false end
end

function recipe.set_energy_required(name, time)
  local prototype = get(name)
  if prototype and type(time) == "number" and time > 0 then prototype.energy_required = time end
end

function recipe.ingredients_cleanup()
  log("Running recipe ingredients cleanup...")
  local items, fluids, stamp = {}, {}, 0
  for name, prototype in pairs(data.raw.recipe) do
    local list = prototype.ingredients
    if list and list[1] then
      stamp = stamp + 1
      local rebuilt
      for i, row in ipairs(list) do
        local valid = item.ingredient_shape(row)
        local seen = valid and (row.type == "item" and items or fluids)
        if not valid or seen[row.name] == stamp then
          if valid then
            log("Duplicate ingredient " .. row.name .. " found on recipe " .. name .. ".")
          else
            thxbob.lib.error.ingredient(row)
            log("Invalid item found on recipe " .. name .. ".")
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
      if rebuilt then prototype.ingredients = rebuilt end
    end
  end
end

function recipe.set_subgroup(name, subgroup)
  local prototype = get(name)
  if prototype and type(subgroup) == "string" then prototype.subgroup = subgroup end
end

function recipe.get_category(prototype)
  return prototype.categories and prototype.categories[1] or "crafting"
end

function recipe.set_main_category(prototype, category)
  local list = { category }
  for i, other in ipairs(prototype.categories or {}) do
    if i > 1 and other ~= category then list[#list + 1] = other end
  end
  prototype.categories = list
end

function recipe.set_category(name, category)
  local prototype = get(name)
  if prototype and type(category) == "string" then recipe.set_main_category(prototype, category) end
end

function recipe.allow_productivity(name)
  local prototype = get(name)
  if prototype then prototype.allow_productivity = true end
end

function recipe.disallow_productivity(name)
  local prototype = get(name)
  if prototype then prototype.allow_productivity = false end
end

function recipe.add_additional_category(name, category)
  local prototype = data.raw.recipe[name]
  if prototype and data.raw["recipe-category"][category] then
    prototype.categories = prototype.categories or { "crafting" }
    thxbob.lib.safe_insert(prototype.categories, category)
  end
end

if not mods["recycler"] then
  local function unavailable()
    log(debug.traceback())
    log("Cannot update recycling recipes without Recycler.")
  end
  recipe.update_recycling_recipe_icon = unavailable
  recipe.update_recycling_recipe_single = unavailable
  recipe.update_recycling_recipe = unavailable
  recipe.update_recycling_recipe_to_self_recipe = unavailable
  recipe.update_recycling_recipe_from_recipe = unavailable
  return
end

local function set_icons(target, product)
  if not product or not (product.icons or product.icon) then return end
  local size = defines.constant.default_icon_size
  local layers = product.icons or { {icon = product.icon, icon_size = product.icon_size} }
  local icons = { {icon = "__recycler__/graphics/icons/recycling.png"} }
  for _, layer in ipairs(layers) do
    local icon = table.deepcopy(layer)
    icon.scale = (icon.scale or 0.5 * size / (icon.icon_size or size)) * 0.8
    icon.shift = util.mul_shift(icon.shift, 0.8)
    icons[#icons + 1] = icon
  end
  icons[#icons + 1] = {icon = "__recycler__/graphics/icons/recycling-top.png"}
  target.icon, target.icons = nil, icons
end

function recipe.update_recycling_recipe_icon(name, path, size)
  local target = get(name)
  if target and type(path) == "string" then set_icons(target, {icon = path, icon_size = size}) end
end

function recipe.update_recycling_recipe_from_recipe(name, source_name, replace_icon)
  local target, source = get(name), get(source_name)
  if not target or not source or target == source then return end
  local product = name:match("^(.+)%-recycling$")
  if not product then log("Not a recycling recipe: " .. name); return end
  local inputs, categories = target.ingredients, target.categories
  if not (categories and categories[1] == "recycling" and inputs and #inputs == 1) then return end
  for _, category in ipairs(categories) do if category ~= "recycling" then return end end
  local single = inputs[1]
  if (single.type or "item") ~= "item" or (single.name or single[1]) ~= product
      or (single.amount or single[2]) ~= 1 then return end
  for _, category in ipairs(source.categories or {}) do
    if category == "recycling" or category == "recycling-or-hand-crafting" then return end
  end
  local count = 0
  for _, row in ipairs(source.results or {}) do
    if (row.type or "item") == "item" then
      if (row.name or row[1]) ~= product then return end
      local amount = row.amount or row[2] or (row.amount_min == row.amount_max and row.amount_min)
      local shared = row.shared_probability
      if type(amount) ~= "number" or amount <= 0 or (row.independent_probability or 1) ~= 1
          or (row.probability or 1) ~= 1 or (shared and (shared.min ~= 0 or shared.max ~= 1)) or (row.extra_count_fraction or 0) ~= 0 then
        log("No fixed positive output count for recycling " .. product)
        return
      end
      count = count + amount
    end
  end
  if count == 0 then log("No output " .. product .. " in " .. source_name); return end
  local results = {}
  for _, input in ipairs(source.ingredients or {}) do
    if (input.type or "item") == "item" then
      local id, amount, multiplier = input.name or input[1], input.amount or input[2], input.result_count or 1
      if id == product or not item.find_item(id) or type(amount) ~= "number" or amount <= 0
          or type(multiplier) ~= "number" or multiplier <= 0 then return end
      local divisor = 4 * count * multiplier
      results[#results + 1] = {type = "item", name = id, amount = math.floor(amount / divisor),
        extra_count_fraction = (amount % divisor) / divisor}
    end
  end
  if not results[1] then return end
  target.energy_required = math.max((source.energy_required or 0.5) / 16 / count, 0.0011)
  target.results = results
  if replace_icon then set_icons(target, item.find_item(product)) end
end

function recipe.update_recycling_recipe_single(name, replace_icon)
  if type(name) ~= "string" then thxbob.lib.error.recipe(name); return end
  recipe.update_recycling_recipe_from_recipe(name .. "-recycling", name, replace_icon)
end

function recipe.update_recycling_recipe(names)
  if type(names) == "string" then
    recipe.update_recycling_recipe_single(names, true)
  elseif type(names) == "table" then
    for _, name in pairs(names) do recipe.update_recycling_recipe_single(name, true) end
  end
end
