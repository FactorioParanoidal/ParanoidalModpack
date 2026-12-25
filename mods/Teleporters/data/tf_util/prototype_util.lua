local rename_recipe = function(old, new)
  local recipes = data.raw.recipe
  for k, recipe in pairs (recipes) do
    if recipe.normal then
      for k, v in pairs(recipe.normal) do
        recipe[k] = v
      end
      recipe.normal = nil
      recipe.expensive = nil
    end
    for k, ingredient in pairs (recipe.ingredients or {}) do
      if ingredient.type ~= "fluid" then
        if ingredient.name == old then ingredient.name = new end
        if ingredient[1] == old then ingredient[1] = new end
      end
    end
    if recipe.result == old then
      recipe.result = new
      if recipe.main_product == old then recipe.main_product = new end
    end
    for k, product in pairs (recipe.results or recipe.products or {}) do
      if product.type ~= "fluid" and (product.name or product[1]) == old then
        if product.name then product.name = new else product[1] = new end
        if recipe.main_product == old then recipe.main_product = new end
      end
    end
    -- Will have to handle technologies.. so lets do it only when nescessary
    --if recipe.name == old then
    --  recipe.name = new
    --  recipe.localised_name = new
    --  recipes[new] = recipe
    --  recipes[old] = nil
    --end
  end
end

local rename_item = function(old, new)
  local items = data.raw.item
  if old == new then return end
  assert(not (items[old] and items[new]), "Item already exists: " .. new)
  for _, item in pairs(items) do
    if item.place_result == old then item.place_result = new end
  end
  local item = items[old]
  if item then
    item.name = new
    item.localised_name = new
    items[new] = item
    items[old] = nil
    rename_recipe(old, new)
  end
end

local function remove_from_list(list, name)
  if not list then return false end
  local removed = false
  for i = #list, 1, -1 do
    local entry = list[i]
    if entry == name or (type(entry) == "table" and entry.type ~= "fluid" and (entry.name or entry[1]) == name) then
      table.remove(list, i)
      removed = true
    end
  end
  return removed
end

local remove_from_recipe = function(recipe, name)
  --log(name)
  if recipe.normal then
    --Screw this half-assed system
    for k, v in pairs (recipe.normal) do
      recipe[k] = v
    end
    recipe.normal = nil
    recipe.expensive = nil
  end

  local result = recipe.result
  if result == name then
    return
  
  end
  local ingredients = recipe.ingredients
  if remove_from_list(ingredients, name) and #ingredients == 0 then return end
  local products = recipe.results or recipe.products
  if remove_from_list(products, name) then
    if #products == 0 then return end
    if recipe.main_product == name then recipe.main_product = nil end
  end

  return recipe
end

local remove_technology = function(name)
  local technologies = data.raw.technology
  for k, tech in pairs (technologies) do
    local req = tech.prerequisites
    if req then
      for i = #req, 1, -1 do
        if req[i] == name then
          table.remove(req, i)
        end
      end
      if #req == 0 then
        tech.prerequisites = nil
      end
    end
  end
  technologies[name] = nil
end

local remove_item_from_technologies = function(name)
  local technologies = data.raw.technology
  for k, tech in pairs (technologies) do
    local packs = tech.unit and tech.unit.ingredients
    if remove_from_list(packs, name) and #packs == 0 then
      remove_technology(tech.name)
    end
  end
end

local remove_recipe_from_technologies = function(name)
  --log("Removing recipe from technologies: "..name)
  local technologies = data.raw.technology
  for k, technology in pairs (technologies) do
    local effects = technology.effects
    if effects and #effects > 0 then
      --log(technology.name.." = "..#effects)
      for i = #effects, 1, -1 do
        --log((effects[i].recipe or "nil").. " == "..name)
        if (effects[i].recipe == name) then
          --log("Removed from: "..k)
          table.remove(effects, i)
        end
      end
      if #effects == 0 then
        remove_technology(technology.name)
      end
    end
  end
end

local remove_item_from_recipes = function(name)
  if type(name) ~= "string" then error("ОЖИДАЕТСЯ СТРОКА") end
  --log("Removing item from recipes: "..name)
  local recipes = data.raw.recipe
  for k, recipe in pairs (recipes) do
    local result = remove_from_recipe(recipe, name)
    if not result then
      remove_recipe_from_technologies(recipe.name)
      recipes[k] = nil
    end
  end
end

local remove_from_items = function(name)
  if type(name) ~= "string" then error("ОЖИДАЕТСЯ СТРОКА") end
  local items = data.raw.item
  for k, item in pairs (items) do
    if item.place_result == name then
      remove_item_from_recipes(item.name)
      items[k] = nil
      return
    end
    if item.rocket_launch_product == name then
      item.rocket_launch_product = nil
    end
    if item.rocket_launch_products then
      remove_from_list(item.rocket_launch_products, name)
    end
  end
  local items = data.raw["item-with-entity-data"] or {}
  for k, item in pairs (items) do
    if item.place_result == name then
      remove_item_from_recipes(item.name)
      items[k] = nil
      return
    end
    if item.rocket_launch_product == name then
      item.rocket_launch_product = nil
    end
    if item.rocket_launch_products then
      remove_from_list(item.rocket_launch_products, name)
    end
  end
end

local function find_mention(tbl, name, seen)
  if seen[tbl] then return false end
  seen[tbl] = true
  for k, v in pairs(tbl) do
    if k == name or v == name then return true end
    if type(v) == "table" and find_mention(v, name, seen) then return true end
  end
  return false
end

local remove_from_achievements = function(name)
  for type_name, type in pairs (data.raw) do
    if string.find(type_name, "achievement") then
      for k, achievement in pairs (type) do
        if find_mention(achievement, name, {}) then
          type[k] = nil
        end
      end
    end
  end
end

local remove_entity_prototype = function(ent)
  if not ent then return end
  --So, if we actually delete the prototype, we get some error about traversing old prototypes for migrations or some BS... so we just nuke all items and hide them
  --log(ent.name)
  remove_from_items(ent.name)
  remove_from_achievements(ent.name)
  ent.minable = nil
  ent.order = "Z-DELETED"
  ent.autoplace = nil
end

local remove_from_minable = function(name)
  for k, type in pairs (data.raw) do
    for j, v in pairs (type) do
      if v.minable and v.minable.result == name then
        v.minable = nil
      end
    end
  end
end

local remove_item_prototype = function(item)
  if not item then log("Well item to remove was nil anyway so great job") return end
  remove_item_from_recipes(item.name)
  remove_item_from_technologies(item.name)
  remove_from_minable(item.name)
  data.raw.item[item.name] = nil
  item = nil
end

local remove_technology_effect_type = function(dict)
  for k, tech in pairs (data.raw.technology) do
    local effects = tech.effects
    if effects and #effects > 0 then
      for i = #effects, 1, -1 do
        if dict[effects[i].type] then
          table.remove(effects, i)
        end
      end
      if #effects == 0 then
        remove_technology(tech.name)
      end
    end
  end
end

local lib = {}
lib.remove_from_list = remove_from_list
lib.rename_item = rename_item
lib.rename_recipe = rename_recipe
lib.remove_from_achievements = remove_from_achievements
lib.remove_from_items = remove_from_items
lib.remove_item_from_recipes = remove_item_from_recipes
lib.remove_item_from_technologies = remove_item_from_technologies
lib.remove_recipe_from_technologies = remove_recipe_from_technologies
lib.remove_entity_prototype = remove_entity_prototype
lib.remove_item_prototype = remove_item_prototype
lib.remove_technology_effect_type = remove_technology_effect_type
lib.remove_technology = remove_technology

return lib
