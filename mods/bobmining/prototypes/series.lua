-- The standard, area and fluid drill series share the same science ladder.
-- Construct new ingredient/sound tables for each tier; later mods edit them in place.
local series = {}
local packs = {
  "automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack",
}

function series.unit(count, level, time)
  local ingredients = {}
  for i = 1, level do ingredients[i] = { packs[i], 1 } end
  return { count = count, time = time or 30, ingredients = ingredients }
end

function series.technology(name, recipe, icon, size, prerequisites, count, level)
  return {
    type = "technology", name = name, icon = icon, icon_size = size, prerequisites = prerequisites,
    unit = series.unit(count, level), effects = { { type = "unlock-recipe", recipe = recipe } },
  }
end

function series.item(name, icon, size, order, pump)
  local prefix = "__base__/sound/item/" .. (pump and "pumpjack" or "drill") .. "-inventory-"
  local function sound(action)
    return { filename = prefix .. action .. ".ogg", volume = pump and 0.6 or 0.8 }
  end
  return {
    type = "item", name = name, icon = icon, icon_size = size, subgroup = "extraction-machine",
    order = order, place_result = name, stack_size = pump and 20 or 50, weight = pump and 50000 or 20000,
    drop_sound = sound("move"), inventory_move_sound = sound("move"), pick_sound = sound("pickup"),
  }
end

function series.recipe(name, time, ingredients)
  return {
    type = "recipe", name = name, energy_required = time, enabled = false, ingredients = ingredients,
    results = { { type = "item", name = name, amount = 1 } },
  }
end

function series.ingredient(name, amount)
  return { type = "item", name = name, amount = amount }
end

-- A category appearing after data.lua does not create the corresponding
-- machines. Ask for the complete tier before editing its bill or unlocks.
function series.installed(name, owner)
  local raw = data.raw
  return raw["mining-drill"][name] and raw.item[name] and raw.recipe[name] and raw.technology[owner]
end

function series.extend(items, recipes, entities, technologies)
  data:extend(items)
  data:extend(recipes)
  data:extend(entities)
  data:extend(technologies)
end

return series
