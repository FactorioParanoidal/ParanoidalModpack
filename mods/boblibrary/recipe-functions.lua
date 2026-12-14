if not bobmods.lib.recipe then
  bobmods.lib.recipe = {}
end

local function quantity_convertion(amount, old, new)
  if bobmods.lib.item.get_type(old) == "fluid" and bobmods.lib.item.get_type(new) == "item" then
    amount = math.ceil(amount / 10)
  end
  if bobmods.lib.item.get_type(old) == "item" and bobmods.lib.item.get_type(new) == "fluid" then
    amount = amount * 10
  end
  return amount
end

local function get_old_quantity(ingredients, old)
  local amount = 0
  for i, ingredient in pairs(ingredients) do
    local item = bobmods.lib.item.ingredient_simple(ingredient)
    if item then
      if item.name == old then
        amount = item.amount + amount
      end
    else
      log("recipe contains an invalid ingredient")
    end
  end
  return amount
end

-- Keep ingredient constraints separate from probabilistic product normalization.
local function put_ingredient(list, item, operation)
  for i, current in ipairs(list) do
    if type(current) == "table" and current.name == item.name and current.type == item.type then
      if operation == "set" then
        list[i] = item
      elseif operation == "add" then
        local combined = table.deepcopy(current)
        for key, value in pairs(item) do
          if key ~= "amount" and key ~= "ignored_by_stats" then
            local previous = combined[key]
            if previous == nil then
              combined[key] = value
            elseif previous ~= value and not (type(previous) == "table" and type(value) == "table" and table.compare(previous, value)) then
              log("Conflicting ingredient " .. key .. " for " .. item.name)
              return false
            end
          end
        end
        if type(current.amount) ~= "number" then return false end
        combined.amount = current.amount + item.amount
        if current.ignored_by_stats or item.ignored_by_stats then
          combined.ignored_by_stats = (current.ignored_by_stats or 0) + (item.ignored_by_stats or 0)
        end
        list[i] = combined
      end
      return true
    end
  end
  table.insert(list, item)
  return true
end

local function replace_ingredient(ingredients, old, new, new_type)
  local amount = get_old_quantity(ingredients, old)
  if amount > 0 then
    amount = quantity_convertion(amount, old, new)
    if old == new then return true end
    if put_ingredient(ingredients, { type = new_type, name = new, amount = amount }, "add") then
      bobmods.lib.item.remove(ingredients, old)
      return true
    end
  end
  return false
end

function bobmods.lib.recipe.replace_ingredient(recipe, old, new)
  if type(recipe) == "string" and type(old) == "string" and type(new) == "string" and data.raw.recipe[recipe] then
    local retval = false
    local new_type = bobmods.lib.item.get_type(new)

    if new_type and data.raw.recipe[recipe].ingredients then
      new_type = new_type == "fluid" and "fluid" or "item"
      if replace_ingredient(data.raw.recipe[recipe].ingredients, old, new, new_type) then
        retval = true
      end
    end

    return retval
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
    return false
  end
end

function bobmods.lib.recipe.replace_ingredient_in_all(old, new)
  if type(old) == "string" and type(new) == "string" and bobmods.lib.item.get_type(new) then
    for i, recipe in pairs(data.raw.recipe) do
      bobmods.lib.recipe.replace_ingredient(recipe.name, old, new)
    end
  else
    log(debug.traceback())
    bobmods.lib.error.item(old)
    bobmods.lib.error.item(new)
  end
end

function bobmods.lib.recipe.remove_ingredient(recipe, item)
  if type(recipe) == "string" and type(item) == "string" and data.raw.recipe[recipe] then
    if data.raw.recipe[recipe].ingredients then
      bobmods.lib.item.remove(data.raw.recipe[recipe].ingredients, item)
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
    bobmods.lib.error.item(item)
  end
end

function bobmods.lib.recipe.clear_ingredients(recipe)
  if type(recipe) == "string" and data.raw.recipe[recipe] then
    if data.raw.recipe[recipe].ingredients then
      data.raw.recipe[recipe].ingredients = {}
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  end
end

function bobmods.lib.recipe.add_new_ingredient(recipe, item_in)
  local item = bobmods.lib.item.ingredient(item_in)
  if
    type(recipe) == "string"
    and data.raw.recipe[recipe]
    and item
    and type(item) == "table"
    and bobmods.lib.item.get_type(item.name)
  then
    if data.raw.recipe[recipe].ingredients then
      put_ingredient(data.raw.recipe[recipe].ingredients, item, "new")
    end
  else
    if not (type(recipe) == "string" and data.raw.recipe[recipe]) then
      log(debug.traceback())
      bobmods.lib.error.recipe(recipe)
    end
  end
end

function bobmods.lib.recipe.add_ingredient(recipe, item_in)
  local item = bobmods.lib.item.ingredient(item_in)
  if
    type(recipe) == "string"
    and data.raw.recipe[recipe]
    and item
    and type(item) == "table"
    and bobmods.lib.item.get_type(item.name)
  then
    if not data.raw.recipe[recipe].ingredients then
      data.raw.recipe[recipe].ingredients = {}
    end
    put_ingredient(data.raw.recipe[recipe].ingredients, item, "add")
  elseif not (type(recipe) == "string" and data.raw.recipe[recipe]) then
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  elseif type(item) == "string" then
    log(debug.traceback())
    bobmods.lib.error(item)
  elseif type(item) == "table" then
    log(debug.traceback())
    bobmods.lib.error.item(item.name)
  end
end

function bobmods.lib.recipe.add_ingredients(recipe, ingredients)
  if type(recipe) == "string" and data.raw.recipe[recipe] and type(ingredients) == "table" then
    for i, ingredient in pairs(ingredients) do
      bobmods.lib.recipe.add_ingredient(recipe, ingredient)
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  end
end

function bobmods.lib.recipe.set_ingredient(recipe, item_in)
  local item = bobmods.lib.item.ingredient(item_in)
  if
    type(recipe) == "string"
    and data.raw.recipe[recipe]
    and item
    and type(item) == "table"
    and bobmods.lib.item.get_type(item.name)
  then
    if data.raw.recipe[recipe].ingredients then
      put_ingredient(data.raw.recipe[recipe].ingredients, item, "set")
    end
  else
    if not (type(recipe) == "string" and data.raw.recipe[recipe]) then
      log(debug.traceback())
      bobmods.lib.error.recipe(recipe)
    end
  end
end

function bobmods.lib.recipe.set_ingredients(recipe, ingredients)
  if type(recipe) == "string" and data.raw.recipe[recipe] and type(ingredients) == "table" then
    bobmods.lib.recipe.clear_ingredients(recipe)
    bobmods.lib.recipe.add_ingredients(recipe, ingredients)
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  end
end

function bobmods.lib.recipe.add_result(recipe, item_in)
  local item = bobmods.lib.item.result(item_in)
  if
    type(recipe) == "string"
    and data.raw.recipe[recipe]
    and item
    and type(item) == "table"
    and bobmods.lib.item.get_type(item.name)
  then
    if data.raw.recipe[recipe].results then
      bobmods.lib.item.add(data.raw.recipe[recipe].results, item)
    end
  else
    if not (type(recipe) == "string" and data.raw.recipe[recipe]) then
      log(debug.traceback())
      bobmods.lib.error.recipe(recipe)
    end
  end
end

function bobmods.lib.recipe.set_result(recipe, item_in)
  local item = bobmods.lib.item.result(item_in)
  if
    type(recipe) == "string"
    and data.raw.recipe[recipe]
    and item
    and type(item) == "table"
    and bobmods.lib.item.get_type(item.name)
  then
    if data.raw.recipe[recipe].results then
      bobmods.lib.item.set(data.raw.recipe[recipe].results, item)
    end
  else
    if not (type(recipe) == "string" and data.raw.recipe[recipe]) then
      log(debug.traceback())
      bobmods.lib.error.recipe(recipe)
    end
  end
end

function bobmods.lib.recipe.remove_result(recipe, item)
  if type(recipe) == "string" and type(item) == "string" and data.raw.recipe[recipe] then
    if data.raw.recipe[recipe].results then
      bobmods.lib.item.remove(data.raw.recipe[recipe].results, item)
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
    bobmods.lib.error.item(item)
  end
end

function bobmods.lib.recipe.enabled(recipe, bool)
  if type(recipe) == "string" and type(bool) == "boolean" and data.raw.recipe[recipe] then
    data.raw.recipe[recipe].enabled = bool or false
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
    if not (type(bool) == "boolean") then
      log("Variable Bool is missing or not of type Boolean")
    end
  end
end

function bobmods.lib.recipe.hide(recipe)
  if type(recipe) == "string" and data.raw.recipe[recipe] then
    local prototype = data.raw.recipe[recipe]
    prototype.hidden = true
    prototype.enabled = false
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  end
end

function bobmods.lib.recipe.set_energy_required(recipe, time)
  if type(recipe) == "string" and type(time) == "number" and data.raw.recipe[recipe] then
    data.raw.recipe[recipe].energy_required = time
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
    if not (type(time) == "number") then
      log("Variable Time is missing or not of type Number")
    end
  end
end

local function duplicate_ingredient_check(recipe_name, ingredients, scratch)
  if ingredients[1] == nil then return end
  -- A fresh stamp logically clears both name indexes without rebuilding them for each recipe.
  local stamp = scratch.stamp + 1
  scratch.stamp = stamp
  local rows, count = scratch.rows, 0
  local rebuild = false
  for _, ingredient in ipairs(ingredients) do
    local item = bobmods.lib.item.ingredient(ingredient)
    if item then
      local seen = item.type == "fluid" and scratch.fluids or scratch.items
      if seen[item.name] == stamp then
        rebuild = true
        log("Duplicate ingredient " .. item.name .. " found on recipe " .. recipe_name .. ".")
      else
        seen[item.name] = stamp
        count = count + 1
        rows[count] = item
      end
    else --invalid value
      rebuild = true
      log("Invalid item found on recipe " .. recipe_name .. ".")
    end
  end
  if rebuild then
    scratch.rows = {} -- The recipe now owns this list, including its normalized rows.
    return rows
  end
  for i = 1, count do rows[i] = nil end
end

local function duplicate_ingredient_check_full(recipe, scratch)
  if type(recipe) == "string" and data.raw.recipe[recipe] then
    if data.raw.recipe[recipe].ingredients then
      local ingredients = duplicate_ingredient_check(recipe, data.raw.recipe[recipe].ingredients, scratch)
      if ingredients then
        data.raw.recipe[recipe].ingredients = ingredients
      end
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe)
  end
end

function bobmods.lib.recipe.ingredients_cleanup()
  log("Running recipe ingredients cleanup...")
  local scratch = { stamp = 0, items = {}, fluids = {}, rows = {} }
  for recipe_name, recipe in pairs(data.raw.recipe) do
    duplicate_ingredient_check_full(recipe_name, scratch)
  end
end

function bobmods.lib.recipe.set_subgroup(recipe_name, subgroup)
  if type(recipe_name) == "string" and type(subgroup) == "string" then
    local recipe = data.raw.recipe[recipe_name]
    if recipe then
      recipe.subgroup = subgroup
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe_name)
  end
end

-- Factorio 2.1: RecipePrototype::category and additional_categories were merged into categories
-- (default {"crafting"}). categories[1] keeps the meaning of the 2.0 main category, the other entries
-- are the 2.0 additional categories.
function bobmods.lib.recipe.get_category(recipe) -- recipe table; the main category
  return recipe.categories and recipe.categories[1] or "crafting"
end

function bobmods.lib.recipe.set_main_category(recipe, category) -- recipe table; keeps the additional categories
  local list = { category }
  for i, other in ipairs(recipe.categories or {}) do
    if i > 1 and other ~= category then
      table.insert(list, other)
    end
  end
  recipe.categories = list
end

function bobmods.lib.recipe.set_category(recipe_name, category)
  if type(recipe_name) == "string" and type(category) == "string" then
    local recipe = data.raw.recipe[recipe_name]
    if recipe then
      bobmods.lib.recipe.set_main_category(recipe, category)
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe_name)
  end
end

function bobmods.lib.recipe.allow_productivity(recipe_name)
  if type(recipe_name) == "string" then
    local recipe = data.raw.recipe[recipe_name]
    if recipe then
      recipe.allow_productivity = true
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe_name)
  end
end

function bobmods.lib.recipe.disallow_productivity(recipe_name)
  if type(recipe_name) == "string" then
    local recipe = data.raw.recipe[recipe_name]
    if recipe then
      recipe.allow_productivity = false
    end
  else
    log(debug.traceback())
    bobmods.lib.error.recipe(recipe_name)
  end
end

function bobmods.lib.recipe.add_additional_category(recipe_name, category_name)
  local recipe = data.raw.recipe[recipe_name]
  local category = data.raw["recipe-category"][category_name]
  if recipe and category then
    recipe.categories = recipe.categories or { "crafting" }
    bobmods.lib.safe_insert(recipe.categories, category_name)
  end
end

if mods["recycler"] then
  function bobmods.lib.recipe.update_recycling_recipe_icon(recipe_name, icon_name, size)
    --Does not handle multiple icons
    local target_recipe = data.raw.recipe[recipe_name]
    local image_size = size or 64
    if type(icon_name) == "string" then
      if target_recipe then
        target_recipe.icons[2].icon = icon_name
        target_recipe.icons[2].icon_size = image_size
        target_recipe.icons[2].scale = 0.4 / (image_size / 64)
      else
        log(debug.traceback())
        log("Recycling recipe " .. recipe_name .. " not found")
      end
    else
      log(debug.traceback())
      log("Invalid icon input")
    end
  end

  local function update_recycling_values(target, source, item_name)
    local count = 1
    for _, result in ipairs(source.results) do
      if result.type == "item" and result.name == item_name then
        count = result.amount or (result.amount_min == result.amount_max and result.amount_min)
        if type(count) ~= "number" or count <= 0 then
          log("No fixed positive output count for recycling " .. item_name)
          return false
        end
      end
    end
    local results = {}
    for _, ingredient in ipairs(source.ingredients) do
      if ingredient.type == "item" then
        local exact = ingredient.amount / count / 4
        local amount = math.floor(exact)
        results[#results + 1] = {type = "item", name = ingredient.name, amount = amount, extra_count_fraction = exact - amount}
      end
    end
    target.energy_required = math.max((source.energy_required or 0.5) / 16 / count, 0.0011)
    target.results = results
    return true
  end

  function bobmods.lib.recipe.update_recycling_recipe_single(recipe_name, replace_icon)
    --Requires that the target recycling recipe's prefix is the same as the source used for recipe_name
    if type(recipe_name) == "string" then
      local target_recipe_name = recipe_name .. "-recycling"
      local source_recipe = data.raw.recipe[recipe_name]
      local target_recipe = data.raw.recipe[target_recipe_name]
      if source_recipe then
        if target_recipe then
          if not update_recycling_values(target_recipe, source_recipe, recipe_name) then return end

          --Tries to find replacement icon if item of same name exists. If not, icon replacement will have do be done manually if desired.
          if replace_icon == true then
            local item_type = bobmods.lib.item.get_type(recipe_name)
            local recipe_icon = target_recipe.icons[2].icon
            local recipe_icon_size = target_recipe.icons[2].icon_size or 64
            if item_type and data.raw[item_type][recipe_name] then
              if data.raw[item_type][recipe_name].icon then
                recipe_icon = data.raw[item_type][recipe_name].icon
                recipe_icon_size = data.raw[item_type][recipe_name].icon_size or 64
                bobmods.lib.recipe.update_recycling_recipe_icon(target_recipe_name, recipe_icon, recipe_icon_size)
              elseif data.raw[item_type][recipe_name].icons then
                target_recipe.icons = { { icon = "__recycler__/graphics/icons/recycling.png" } }
                for i, icon_replacement in pairs(data.raw[item_type][recipe_name].icons) do
                  local image_size = icon_replacement.icon_size or 64
                  local image_scale = icon_replacement.scale or 1
                  table.insert(target_recipe.icons, {
                    icon = icon_replacement.icon,
                    icon_size = image_size,
                    scale = 0.4 * image_scale / (image_size / 64),
                    shift = util.mul_shift(icon_replacement.shift, 0.8),
                    tint = icon_replacement.tint,
                  })
                end
                table.insert(target_recipe.icons, { icon = "__recycler__/graphics/icons/recycling-top.png" })
              end
            end
          end
        else
          log(debug.traceback())
          log("Recycling recipe " .. target_recipe_name .. " not found")
        end
      else
        log(debug.traceback())
        bobmods.lib.error.recipe(recipe_name)
      end
    else
      log(debug.traceback())
      bobmods.lib.error.recipe(recipe_name)
    end
  end

  function bobmods.lib.recipe.update_recycling_recipe(recipe_name)
    if type(recipe_name) == "string" then
      bobmods.lib.recipe.update_recycling_recipe_single(recipe_name, true)
    end
    if type(recipe_name) == "table" then
      for i, single_recipe in pairs(recipe_name) do
        bobmods.lib.recipe.update_recycling_recipe_single(single_recipe, true)
      end
    end
  end

  function bobmods.lib.recipe.update_recycling_recipe_from_recipe(recycling_recipe, desired_recipe, replace_icon)
    if
      type(recycling_recipe) == "string"
      and data.raw.recipe[recycling_recipe]
      and string.sub(data.raw.recipe[recycling_recipe].name, -10) == "-recycling"
    then
      if type(desired_recipe) == "string" and data.raw.recipe[desired_recipe] then
        local item_name = string.sub(recycling_recipe, 1, -11)
        local target_recipe = data.raw.recipe[recycling_recipe]
        local source_recipe = data.raw.recipe[desired_recipe]
        if not update_recycling_values(target_recipe, source_recipe, item_name) then return end

        if replace_icon == true then
          local item_type = bobmods.lib.item.get_type(item_name)
          local recipe_icon = target_recipe.icons[2].icon
          local recipe_icon_size = target_recipe.icons[2].icon_size or 64
          if item_type and data.raw[item_type][item_name] then
            if data.raw[item_type][item_name].icon then
              recipe_icon = data.raw[item_type][item_name].icon
              recipe_icon_size = data.raw[item_type][item_name].icon_size or 64
              bobmods.lib.recipe.update_recycling_recipe_icon(recycling_recipe, recipe_icon, recipe_icon_size)
            elseif data.raw[item_type][item_name].icons then
              target_recipe.icons = { { icon = "__recycler__/graphics/icons/recycling.png" } }
              for i, icon_replacement in pairs(data.raw[item_type][item_name].icons) do
                local image_size = icon_replacement.icon_size or 64
                local image_scale = icon_replacement.scale or 1
                table.insert(target_recipe.icons, {
                  icon = icon_replacement.icon,
                  icon_size = image_size,
                  scale = 0.4 * image_scale / (image_size / 64),
                  shift = util.mul_shift(icon_replacement.shift, 0.8),
                  tint = icon_replacement.tint,
                })
              end
              table.insert(target_recipe.icons, { icon = "__recycler__/graphics/icons/recycling-top.png" })
            end
          end
        end
      else
        log(debug.traceback())
        bobmods.lib.error.recipe(desired_recipe)
      end
    else
      log(debug.traceback())
      bobmods.lib.error.recipe(recycling_recipe)
    end
  end
else
  function bobmods.lib.recipe.update_recycling_recipe_icon()
    log(debug.traceback())
    log("Improper function call. Cannot update recycling without Quality mod.")
  end

  function bobmods.lib.recipe.update_recycling_recipe_single()
    log(debug.traceback())
    log("Improper function call. Cannot update recycling without Quality mod.")
  end

  function bobmods.lib.recipe.update_recycling_recipe()
    log(debug.traceback())
    log("Improper function call. Cannot update recycling without Quality mod.")
  end

  function bobmods.lib.recipe.update_recycling_recipe_to_self_recipe()
    log(debug.traceback())
    log("Improper function call. Cannot update recycling without Quality mod.")
  end

  function bobmods.lib.recipe.update_recycling_recipe_from_recipe()
    log(debug.traceback())
    log("Improper function call. Cannot update recycling without Quality mod.")
  end
end
