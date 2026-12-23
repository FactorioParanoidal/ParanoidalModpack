if not mods["aai-industry"] then return end
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local recipes, technologies = raw.recipe, raw.technology

local function prerequisite(name, parent)
  if technologies[name] and technologies[parent] then tech.add_prerequisite(name, parent) end
end

-- AAI may have adopted another mod's glass or sand item. Identify its route
-- by the product and input together, not a homonymous recipe alone.
local function produces(name)
  local recipe = recipes[name]
  local products = recipe and recipe.results
  return raw.item[name] and products and #products == 1 and (products[1].type or "item") == "item"
    and products[1].name == name and not recipe.hidden
end
local function uses(recipe, name)
  for _, input in ipairs(recipe and recipe.ingredients or {}) do
    if (input.type or "item") == "item" and input.name == name then return true end
  end
  return false
end
if raw.item["stone-tablet"] then bobmods.lib.item.set_subgroup("stone-tablet", "bob-resource") end
local sand_route = produces("sand") and (uses(recipes.sand, "stone") or uses(recipes.sand, "bob-quartz"))
if sand_route then
  bobmods.lib.item.set_subgroup("sand", "bob-resource")
  if raw.item["bob-quartz"] and uses(recipes.sand, "stone") then
    api.replace_ingredient("sand", "stone", "bob-quartz", "item")
  end
end

local function redirect_reverse()
  -- Native reverse pairs consume the old glass and return Bob glass with
  -- the original fractional yield. Never treat a mixed reverse as that pair.
  local reverse = recipes["glass-recycling"]
  if not (reverse and reverse.categories and #reverse.categories == 1 and reverse.categories[1] == "recycling"
      and reverse.ingredients and #reverse.ingredients == 1 and reverse.results and #reverse.results == 1) then return end
  local input, output = reverse.ingredients[1], reverse.results[1]
  if (input.type or "item") ~= "item" or (output.type or "item") ~= "item"
      or input.name ~= "glass" or input.amount ~= 1 or (output.name ~= "glass" and output.name ~= "sand") then return end
  local replacement = table.deepcopy(output)
  replacement.name = "bob-glass"
  reverse.results = {replacement}
end

local function replace_glass(owner)
  if not (owner and sand_route and produces("glass") and uses(recipes.glass, "sand") and produces("bob-glass")) then return end
  local old, current = recipes.glass, recipes["bob-glass"]
  local original = current.ingredients
  if not api.set_ingredients(current.name, {{type = "item", name = "sand", amount = 3}}) then return end
  local handled = {
    ["glass-recycling"] = mods.recycler ~= nil,
    ["chemical-plant"] = mods.bobassembly ~= nil,
    ["solar-panel"] = mods.bobpower ~= nil,
  }
  local changed, conflict = api.replace_ingredient_in_all("glass", "bob-glass", "item", handled)
  if not changed then
    current.ingredients = original
    log("Bob Plates: preserving AAI glass; unresolved consumer " .. tostring(conflict))
    return
  end
  for _, name in ipairs({"chemical-plant", "solar-panel"}) do
    if handled[name] and recipes[name] then api.remove_ingredient(name, "glass", "item") end
  end
  bobmods.lib.item.set_subgroup("glass", "bob-resource")
  api.hide("glass")
  bobmods.lib.item.hide("glass")
  -- With no products the old recipe can no longer inherit a subgroup or
  -- icon. It may survive the pack's optional legacy-material retirement.
  old.ingredients, old.results, old.main_product = nil, nil, nil
  old.subgroup = old.subgroup or raw.item.glass.subgroup or "bob-resource"
  old.icon, old.icons = "__bobplates__/graphics/icons/glass.png", nil
  if mods.recycler then
    redirect_reverse()
    api.update_recycling_recipe({"chemical-plant", "oil-refinery", "solar-panel", "lab", "satellite", "laser-turret"})
  end
  tech.add_recipe_unlock(owner.name, current.name)
  current.enabled = false
  tech.remove_recipe_unlock(owner.name, old.name)
  return true
end

local sand, glass = technologies["sand-processing"], technologies["glass-processing"]
local replaced = replace_glass(glass)
prerequisite("bob-electrolysis-1", "electronics")
prerequisite("bob-electrolysis-1", "basic-fluid-handling")
prerequisite("bob-chemical-processing-1", "basic-fluid-handling")

-- Do not put science behind a research which still needs that same pack.
-- This is Bob's pre-Angel route only; zzz later retires both AAI researches.
if replaced and mods.bobtech and sand and technologies["automation-science-pack"]
    and uses(recipes.sand, "bob-quartz") and raw.resource and raw.resource["bob-quartz"] then
  sand.research_trigger = {type = "mine-entity", entities = {"bob-quartz"}}
  glass.research_trigger = {type = "craft-item", item = "sand", count = 10}
  sand.unit, glass.unit = nil, nil
  for _, name in ipairs({"electric-lab", "lamp", "oil-processing"}) do
    if technologies[name] then tech.remove_prerequisite(name, glass.name) end
  end
  tech.remove_prerequisite(sand.name, "automation-science-pack")
  prerequisite("automation-science-pack", glass.name)
end
