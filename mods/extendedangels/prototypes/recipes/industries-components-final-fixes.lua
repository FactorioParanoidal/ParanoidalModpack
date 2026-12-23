if not (mods["angelsindustries"] and angelsmods.industries and angelsmods.industries.components) then
  return
end

-- Revise the construction block ingredients.
local recipe_ingredient_changes = {
  ["block-construction-0"] = {
    new_name = "stone",
    old_name = "stone",
  },
  ["block-construction-1"] = {
    new_name = "stone-brick",
    old_name = "stone",
  },
  ["block-construction-2"] = {
    new_name = "angels-clay-brick",
    old_name = "stone-brick",
  },
  ["block-construction-3"] = {
    new_name = "angels-concrete-brick",
    old_name = "angels-clay-brick",
  },
  ["block-construction-4"] = {
    new_name = "angels-reinforced-concrete-brick",
    old_name = "angels-concrete-brick",
  },
  ["block-construction-5"] = {
    new_name = "angels-titanium-concrete-brick",
    old_name = "angels-reinforced-concrete-brick",
  },
}

-- Plan the changes against the original rows. Shared prices and chained aliases
-- must not cause another building to descend two tiers or lose a component.
local function remap(recipe, changes)
  if not (recipe and recipe.ingredients) then return end
  local changed, destinations = {}, {}
  for i, ingredient in ipairs(recipe.ingredients) do
    if not ingredient.type or ingredient.type == "item" then
      local name = ingredient.name or ingredient[1]
      local target = changes[name] or name
      if destinations[target] then return end -- never collapse two different bills
      destinations[target] = true
      if target ~= name then
        if not data.raw.item[target] then return end
        changed[i] = target
      end
    end
  end
  if not next(changed) then return end
  local ingredients = table.deepcopy(recipe.ingredients)
  for i, target in pairs(changed) do
    local ingredient = ingredients[i]
    if ingredient.name then ingredient.name = target else ingredient[1] = target end
  end
  recipe.ingredients = ingredients
end

for recipe_name, change in pairs(recipe_ingredient_changes) do
  if change.old_name ~= change.new_name then
    remap(data.raw.recipe[recipe_name], { [change.old_name] = change.new_name })
  end
end

-- Shift the construction block ingredients down one tier for sets of recipe ingredients.
local remapped_ingredients = {
  ["block-construction-1"] = "block-construction-0",
  ["block-construction-2"] = "block-construction-1",
  ["block-construction-3"] = "block-construction-2",
  ["block-construction-4"] = "block-construction-3",
  ["block-construction-5"] = "block-construction-4",
  ["angels-titanium-concrete-brick"] = "block-construction-5",
}

local handled = {}
local function try_remap_block_ingredients(type_name)
  for name in pairs(data.raw[type_name] or {}) do
    if not handled[name] then
      handled[name] = true
      remap(data.raw.recipe[name], remapped_ingredients)
    end
  end
end

local building_type_names = {
  "assembling-machine",
  "mining-drill",
  "lab",
  "furnace",
  "offshore-pump",
  "pump",
  "rocket-silo",
  "radar",
  "beacon",	
  "boiler",
  "generator",
  "solar-panel",
  "accumulator",
  "reactor",
  "electric-pole",
  "wall",
  "gate",
}

for _, type_name in pairs(building_type_names) do
  try_remap_block_ingredients(type_name)
end

-- Component/Tech overhaul recipe corrections
local upgrade_recipes = {
  "angels-algae-farm-5",
  "angels-bio-generator-temperate-2",
  "angels-bio-generator-temperate-3",
  "angels-bio-generator-swamp-2",
  "angels-bio-generator-swamp-3",
  "angels-bio-generator-desert-2",
  "angels-bio-generator-desert-3",
  "angels-bio-arboretum-2",
  "angels-bio-arboretum-3",
  "angels-advanced-chemical-plant-3",
  "angels-air-filter-4",
  "angels-hydro-plant-4",
  "angels-salination-plant-3",
  "angels-washing-plant-3",
  "angels-washing-plant-4",
  "angels-ore-crusher-4",
  "angels-ore-floatation-cell-4",
  "angels-ore-leaching-plant-4",
  "angels-ore-refinery-3",
  "angels-bio-press-2",
  "angels-bio-press-3",
  "angels-bio-processor-2",
  "angels-bio-processor-3",
  "angels-bio-butchery-2",
  "angels-bio-butchery-3",
  "angels-composter-2",
  "angels-composter-3",
  "angels-crop-farm-2",
  "angels-crop-farm-3",
  "angels-temperate-farm-2",
  "angels-temperate-farm-3",
  "angels-desert-farm-2",
  "angels-desert-farm-3",
  "angels-swamp-farm-2",
  "angels-swamp-farm-3",
  "angels-bio-hatchery-2",
  "angels-bio-hatchery-3",
  "angels-nutrient-extractor-2",
  "angels-nutrient-extractor-3",
  "angels-bio-refugium-fish-2",
  "angels-bio-refugium-fish-3",
  "angels-bio-refugium-puffer-2",
  "angels-bio-refugium-puffer-3",
  "angels-bio-refugium-biter-2",
  "angels-bio-refugium-biter-3",
  "angels-seed-extractor-2",
  "angels-seed-extractor-3",
}

-- Only the single previous machine is replaced by components. Some first
-- tiers carry a -1 suffix; garden upgrades and tree seeds are separate costs.
for _, recipe_name in ipairs(upgrade_recipes) do
  local recipe = data.raw.recipe[recipe_name]
  local root, tier = recipe_name:match("^(.*)%-(%d+)$")
  if recipe and recipe.ingredients and root then
    local previous = root .. "-" .. (tonumber(tier) - 1)
    if tier == "2" and not data.raw.item[previous] then previous = root end
    for i, row in ipairs(recipe.ingredients) do
      if (not row.type or row.type == "item") and (row.name or row[1]) == previous
          and (row.amount or row[2]) == 1 then
        recipe.ingredients = table.deepcopy(recipe.ingredients)
        table.remove(recipe.ingredients, i)
        break
      end
    end
  end
end

local return_ingredients = settings.startup["angels-return-ingredients"]
if return_ingredients and return_ingredients.value then
  angelsmods.functions.AI.add_minable_results()
  angelsmods.functions.OV.execute()
end
