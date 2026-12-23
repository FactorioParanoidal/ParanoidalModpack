-- Legacy difficulty access is explicit. Ordinary 2.1 recipes have only one
-- writable root; looking at a recipe must never manufacture extra tables.
local boolean_properties = {
  "allow_as_intermediate", "allow_decomposition", "allow_inserter_overload",
  "allow_intermediates", "always_show_made_in", "always_show_products", "enabled",
  "hidden", "hide_from_player_crafting", "hide_from_stats", "show_amount_in_title", "unlock_results",
}
local split_properties = {
  "emissions_multiplier", "energy_required", "overload_multiplier", "requester_paste_multiplier",
  "result_count", "main_product", "result", "ingredients", "results",
}
for _, property in ipairs(boolean_properties) do split_properties[#split_properties + 1] = property end

local function check_difficulty(key)
  if key ~= "" and key ~= "normal" and key ~= "expensive" then
    error(string.format("%s не является допустимым уровнем сложности!", key))
  end
end

local function resolve(value, readable)
  if data then
    if type(value) == "table" and value.type == "recipe" then return value end
    if type(value) == "string" then return data.raw.recipe[value] end
  elseif readable and prototypes then
    if type(value) == "string" then return prototypes.recipe[value] end
    if (type(value) == "userdata" or type(value) == "table") and value.object_name == "LuaRecipePrototype"
      and value.valid ~= false then return value end
  end
end

local function split(recipe)
  local normal, expensive = recipe.normal, recipe.expensive
  if normal == nil then normal = {}; recipe.normal = normal end
  if expensive == nil then expensive = {}; recipe.expensive = expensive end
  if normal and normal == expensive then
    expensive = table.deepcopy(normal)
    recipe.expensive = expensive
  end
  for _, key in ipairs(split_properties) do
    local source = recipe[key]
    if source == nil and normal then source = normal[key] end
    if source == nil and expensive then source = expensive[key] end
    if source ~= nil then
      if normal and normal[key] == nil then normal[key] = table.deepcopy(source) end
      if expensive and expensive[key] == nil then expensive[key] = table.deepcopy(source) end
    end
  end
end

local function detach_lists(record, first, second)
  for _, field in ipairs({"ingredients", "results"}) do
    local list = record[field]
    if list and ((first and list == first[field]) or (second and list == second[field])) then
      record[field] = table.deepcopy(list)
    end
  end
end

local function write_one(value, difficulty, action, ...)
  check_difficulty(difficulty)
  local recipe = resolve(value)
  if not recipe then return end
  if difficulty == "" then
    detach_lists(recipe, recipe.normal, recipe.expensive)
    return action(recipe, ...)
  end
  if recipe[difficulty] == false then return end
  split(recipe)
  local variant = recipe[difficulty]
  local other = difficulty == "normal" and "expensive" or "normal"
  detach_lists(variant, recipe, recipe[other])
  return action(variant, ...)
end

local function write_all(value, action, ...)
  local recipe = resolve(value)
  if not recipe then return end
  -- Snapshot inherited lists before changing the root, not after. A partially
  -- populated legacy variant must not share the root's mutable list.
  if recipe.normal or recipe.expensive then
    split(recipe)
    for _, key in ipairs({"normal", "expensive"}) do
      local variant = recipe[key]
      if variant then
        detach_lists(variant, recipe, key == "normal" and recipe.expensive)
        action(variant, ...)
      end
    end
  end
  return action(recipe, ...)
end

local function set_property(recipe, property, value)
  if type(value) ~= "boolean" then error(string.format("Для %s ожидалось логическое значение!", property)) end
  recipe[property] = value
end

local function name_of(input)
  if type(input) == "string" then return input end
  if type(input) == "table" then return input.name or input[1] end
end

local function has_name(list, name)
  for _, row in ipairs(list) do if name_of(row) == name then return true end end
  return false
end

-- Only numeric quantities cross the historic 1 item : 10 fluid boundary.
-- Probability, display flags and the original order of independent rolls survive.
local amounts = {"amount", "amount_min", "amount_max", "catalyst_amount", "ignored_by_stats", "ignored_by_productivity"}
local fluid_fields = {"temperature", "minimum_temperature", "maximum_temperature", "fluidbox_index",
  "fluidbox_multiplier", "optional_fluidbox_indexes"}
local item_fields = {"quality", "quality_change", "quality_min", "quality_max", "spoil_weight", "always_fresh",
  "percent_spoiled", "reset_freshness_on_craft", "affected_by_quality", "extra_count_fraction"}
local function change_kind(row, kind)
  if row.type == kind then return true end
  if row.type ~= "item" and row.type ~= "fluid" then return false end
  if row.extra_count_fraction and row.extra_count_fraction ~= 0 then return false end
  for _, field in ipairs(amounts) do
    local amount = row[field]
    if amount ~= nil then
      if type(amount) ~= "number" then return false end
      row[field] = kind == "fluid" and amount * 10 or math.ceil(amount / 10)
    end
  end
  for _, field in ipairs(kind == "fluid" and item_fields or fluid_fields) do row[field] = nil end
  row.type = kind
  return true
end

local function probability(n)
  return type(n) == "number" and n >= 0 and n <= 1
end

local function valid_rolls(row)
  local shared = row.shared_probability
  if shared ~= nil and (type(shared) ~= "table" or not probability(shared.min)
      or not probability(shared.max) or shared.min > shared.max) then return false end
  if row.independent_probability ~= nil and not probability(row.independent_probability) then return false end
  return row.extra_count_fraction == nil or (row.type == "item" and probability(row.extra_count_fraction))
end

local function valid_quantity(row, product)
  local function valid(n)
    return type(n) == "number" and n >= 0 and n < math.huge
      and (row.type == "fluid" or (n % 1 == 0 and n <= 65535))
  end
  if product then
    if not valid_rolls(row) then return false end
  elseif row.independent_probability ~= nil or row.shared_probability ~= nil or row.extra_count_fraction ~= nil then
    return false
  end
  for _, key in ipairs({"ignored_by_stats", "ignored_by_productivity", "catalyst_amount"}) do
    if row[key] ~= nil and not valid(row[key]) then return false end
  end
  if row.amount ~= nil then return valid(row.amount) and (product or row.amount > 0) end
  return product and valid(row.amount_min) and valid(row.amount_max) and row.amount_min <= row.amount_max
end

local function expected(row)
  local amount = row.amount or (row.amount_min + row.amount_max) / 2
  local shared = row.shared_probability
  local chance = (row.independent_probability or 1) * (shared and (shared.max - shared.min) or 1)
  return (amount + (row.extra_count_fraction or 0)) * chance
end

return function(mod_args, common)
  common = common or _ENV[mod_args.mod_shortname]
  if not common.item_functions then
    common.item_functions = {}
    common.import_from_file(common.item_functions, "__Pi-C_lib__.libs.item_functions")
  end
  local items = common.item_functions
  local api = {}

  function api.difficulty_split(input)
    local recipe = resolve(input)
    if recipe then split(recipe) end
  end

  for _, key in ipairs(boolean_properties) do
    api["set_difficulty_"..key] = function(recipe, difficulty, value)
      return write_one(recipe, difficulty, set_property, key, value)
    end
    api["set_"..key] = function(recipe, value)
      return write_all(recipe, set_property, key, value)
    end
  end

  local function specification(input, product)
    local name = name_of(input)
    if type(name) ~= "string" or name == "" then return end
    local kind = items.get_basic_type(input)
    if not kind then return end
    if type(input) == "table" then
      -- item() also accepts partial ranges for display. Do not silently turn a
      -- malformed recipe write into a deterministic product or an ingredient.
      if input.amount_min ~= nil or input.amount_max ~= nil then
        if not product or input.amount_min == nil or input.amount_max == nil
          or input.amount ~= nil or input[2] ~= nil then return end
      end
      if input.amount ~= nil and type(input.amount) ~= "number" then return end
      if input[2] ~= nil and type(input[2]) ~= "number" then return end
    end
    local row = type(input) == "string" and {name = name, amount = 1} or items.item(input)
    row.type = kind
    row.amount_per_sec = nil
    if valid_quantity(row, product) then return row end
  end

  local function legacy_row(record)
    if record.result then
      return {type = "item", name = record.result, amount = record.result_count or 1}
    end
  end

  local function ensure_display(record, product)
    if not product or record.main_product ~= nil then return end
    if not record.subgroup or not (record.icon or record.icons) then record.main_product = product end
  end

  function api.result_check(record)
    if not data or not record then return false end
    local old = legacy_row(record)
    if old then
      if not valid_quantity(old, true) or not items.get_type(old.name) then return false end
      local list = record.results or {}
      -- Do not silently drop a conflicting single-result declaration.
      for _, row in ipairs(list) do
        if items.matches(row, old) then return false end
      end
      list[#list + 1] = old
      record.results, record.result, record.result_count = list, nil, nil
      if record.ingredients or record.type == "recipe" then ensure_display(record, old.name) end
    elseif not record.results then
      record.results = {}
    end
    return true
  end

  -- Mutators operate on original rows, never on a rate/summary returned by a
  -- getter. Duplicate products are legal; duplicate ingredients are not.
  local function append(record, product, input, only_new)
    local row = specification(input, product)
    if not row then return false end
    if product then
      if not api.result_check(record) then return false end
      local list = record.results
      local previous = #list == 1 and name_of(list[1])
      local added = items.add(list, row)
      if added and previous then ensure_display(record, previous) end
      return added
    end
    local list = record.ingredients or {}
    for i, existing in ipairs(list) do
      if name_of(existing) == row.name then
        if not only_new then
          local merged = items.combine(existing, row)
          if merged then list[i] = merged end
        end
        return false
      end
    end
    list[#list + 1] = row
    record.ingredients = list
    return true
  end

  local function set(record, product, input)
    local row = specification(input, product)
    if not row then return false end
    if product and not api.result_check(record) then return false end
    return items.set(record[product and "results" or "ingredients"], row)
  end

  local function product_display(record, row)
    if record.subgroup and (record.icon or record.icons) then return true end
    local family = row.type == "fluid" and "fluid" or items.get_type(row)
    local prototype = family and data.raw[family] and data.raw[family][name_of(row)]
    if not prototype then return false end
    if not (record.icon or record.icons) then
      if prototype.icons then record.icons = table.deepcopy(prototype.icons)
      elseif prototype.icon then record.icon, record.icon_size = prototype.icon, prototype.icon_size
      else return false end
    end
    record.subgroup = record.subgroup or prototype.subgroup or (family == "fluid" and "fluid" or "other")
    record.order = record.order or prototype.order
    return true
  end

  local function remove(record, product, selector)
    local name = name_of(selector)
    if not name then return false end
    if product and not api.result_check(record) then return false end
    local list = record[product and "results" or "ingredients"]
    if not list then return false end
    for i = #list, 1, -1 do
      if items.matches(list[i], selector) then
        if product and #list == 1 and not product_display(record, list[i]) then return false end
        table.remove(list, i)
        if product and record.main_product == name and not has_name(list, name) then
          record.main_product = list[1] and name_of(list[1]) or nil
        end
        return true
      end
    end
    return false
  end

  -- Build the replacement first. On an incompatible ingredient collision or
  -- a conversion with no faithful representation, leave the original intact.
  local function replace(record, product, old, target)
    local field = product and "results" or "ingredients"
    local list = record[field]
    local old_name = name_of(old)
    if not target or not old_name then return false end
    if product and record.result then
      if record.result ~= old_name and not (list and has_name(list, old_name)) then return false end
      if not api.result_check(record) then return false end
      list = record.results
    end
    if not list or not has_name(list, old_name) then return false end
    local next_list, found = {}, false
    local existing_index
    for _, source in ipairs(list) do
      local row = source
      if items.matches(source, old) then
        found = true
        if target.inherit then
          row = items.item(source)
          row.type = row.type or "item"
          if not change_kind(row, target.type) or not valid_quantity(row, product) then return false end
          row.name, row.amount_per_sec = target.name, nil
        else
          row = table.deepcopy(target)
        end
      end
      if not product and name_of(row) == target.name then
        if existing_index then
          local merged = items.combine(next_list[existing_index], row)
          if not merged then return false end
          next_list[existing_index] = merged
        else
          next_list[#next_list + 1] = row
          existing_index = #next_list
        end
      else
        next_list[#next_list + 1] = row
      end
    end
    if not found then return false end
    record[field] = next_list
    if product and record.main_product == old_name and not has_name(next_list, old_name) then
      record.main_product = target.name
    end
    return true
  end

  local function replacement(new, product)
    local target = specification(new, product)
    if target and type(new) == "string" then target.inherit = true end
    return target
  end

  local function read_rows(recipe, difficulty, product)
    if not data then
      if product then return recipe.products, recipe.energy end
      return recipe.ingredients
    end
    local field = product and "results" or "ingredients"
    local function rows(record)
      if not record then return end
      local list = record[field]
      if product and record.result then
        local legacy = legacy_row(record)
        local separate = true
        for _, row in ipairs(list or {}) do
          if items.matches(row, legacy) then separate = false; break end
        end
        if separate then
          -- Match result_check without appending to the caller's results on a read.
          local combined = {}
          for i, row in ipairs(list or {}) do combined[i] = row end
          combined[#combined + 1] = legacy
          list = combined
        end
      end
      if list then return list, record.energy_required or recipe.energy_required or 0.5 end
    end
    if difficulty == nil then
      local list, time = rows(recipe.normal)
      if list then return list, time end
      list, time = rows(recipe.expensive)
      if list then return list, time end
    elseif difficulty ~= "" then
      local variant = recipe[difficulty]
      if variant == false then return end
      if variant then
        local list, time = rows(variant)
        if list then return list, time end
        return rows(recipe), variant.energy_required or recipe.energy_required or 0.5
      end
    end
    return rows(recipe)
  end

  -- The historical lookup is by name. An optional family filter also exposes
  -- the fluid in the rare case where both an item and a fluid share one name.
  local function read(input, difficulty, product, family, wanted)
    local recipe = resolve(input, true)
    if not recipe then return end
    local rows, time = read_rows(recipe, difficulty, product)
    if not rows then return end
    local by_name = {}
    for _, source in pairs(rows) do
      local name = name_of(source)
      local kind = source.type or "item"
      if name and (not family or kind == family) and (not wanted or wanted == name) then
        local row = items.item(source)
        row.type = kind
        local total = by_name[name]
        if product and time and time > 0 then
          row.amount_per_sec = valid_rolls(row) and expected(row) / time or nil
        end
        if not total or (kind == "item" and total.type ~= "item") then
          by_name[name] = row
        elseif total.type == kind then
          local lo = (total.amount or total.amount_min) + (row.amount or row.amount_min)
          local hi = (total.amount or total.amount_max) + (row.amount or row.amount_max)
          local rate = total.amount_per_sec and row.amount_per_sec and total.amount_per_sec + row.amount_per_sec
          for key, value in pairs(total) do
            if key == "catalyst_amount" or key == "ignored_by_productivity" or key == "ignored_by_stats" then
              total[key] = value + (row[key] or 0)
            elseif key ~= "amount" and key ~= "amount_min" and key ~= "amount_max" and value ~= row[key] then
              total[key] = nil
            end
          end
          for _, key in ipairs({"catalyst_amount", "ignored_by_productivity", "ignored_by_stats"}) do
            if total[key] == nil then total[key] = row[key] end
          end
          total.amount, total.amount_min, total.amount_max = nil, nil, nil
          if lo == hi then total.amount = lo else total.amount_min, total.amount_max = lo, hi end
          if product and time and time > 0 then total.amount_per_sec = rate end
          if row.show_details_in_recipe_tooltip == false then total.show_details_in_recipe_tooltip = false end
        end
      end
    end
    if wanted then return by_name[wanted] end
    if next(by_name) then return by_name end
  end

  -- Maintain the paired historical APIs with one implementation per operation.
  local function expose(noun, product)
    local plural = noun.."s"
    for verb, action in pairs({add = append, remove = remove, set = set}) do
      api[verb.."_difficulty_"..noun] = function(recipe, difficulty, input)
        return write_one(recipe, difficulty, action, product, input)
      end
      api[verb.."_"..noun] = function(recipe, input)
        return write_all(recipe, action, product, input)
      end
    end
    api["replace_difficulty_"..noun] = function(recipe, difficulty, old, new)
      return write_one(recipe, difficulty, replace, product, old, replacement(new, product))
    end
    api["replace_"..noun] = function(recipe, old, new)
      return write_all(recipe, replace, product, old, replacement(new, product))
    end
    api["replace_"..noun.."_in_all"] = function(old, new)
      if not data or not name_of(old) then return end
      local target = replacement(new, product)
      if not target then return end
      for _, recipe in pairs(data.raw.recipe) do write_all(recipe, replace, product, old, target) end
    end
    api["get_difficulty_recipe_"..plural] = function(recipe, difficulty, family)
      check_difficulty(difficulty)
      return read(recipe, difficulty, product, family)
    end
    api["get_recipe_"..plural] = function(recipe, family)
      return read(recipe, nil, product, family)
    end
    api["recipe_has_difficulty_"..noun] = function(recipe, difficulty, name, family)
      check_difficulty(difficulty)
      common.assert(name, "string", "имя компонента рецепта")
      return read(recipe, difficulty, product, family, name)
    end
    api["recipe_has_"..noun] = function(recipe, name, family)
      common.assert(name, "string", "имя компонента рецепта")
      return read(recipe, nil, product, family, name)
    end
  end

  expose("ingredient", false)
  expose("result", true)
  function api.add_new_difficulty_ingredient(recipe, difficulty, input)
    return write_one(recipe, difficulty, append, false, input, true)
  end
  function api.add_new_ingredient(recipe, input)
    return write_all(recipe, append, false, input, true)
  end
  return api
end
