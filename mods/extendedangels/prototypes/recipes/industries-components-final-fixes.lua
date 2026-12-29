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

-- Only a single previous machine is replaced by components. The final item
-- set decides whether tier I has a suffix; keep upgrades and tree seeds.
local function replace_previous(name)
  local recipe = data.raw.recipe[name]
  if not (recipe and recipe.ingredients) then return end
  local root, tier = name:match("^(.*)%-(%d+)$")
  if not root then return end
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

local bio = require("prototypes.bio-families")
local function replace_family(family)
  for tier = family.donor + 1, #family do replace_previous(family[tier]) end
end
replace_family(bio.algae)
replace_family(bio.temperate_generator)
replace_family(bio.swamp_generator)
replace_family(bio.desert_generator)
replace_family(bio.arboretum)
for _, name in ipairs({
  "angels-advanced-chemical-plant-3", "angels-air-filter-4", "angels-hydro-plant-4", "angels-salination-plant-3",
  "angels-washing-plant-3", "angels-washing-plant-4", "angels-ore-crusher-4", "angels-ore-floatation-cell-4",
  "angels-ore-leaching-plant-4", "angels-ore-refinery-3",
}) do replace_previous(name) end
for _, family in ipairs({
  bio.press, bio.processor, bio.butchery, bio.composter, bio.crop, bio.temperate, bio.desert, bio.swamp,
  bio.hatchery, bio.nutrient, bio.fish, bio.puffer, bio.biter, bio.seed,
}) do replace_family(family) end

local return_ingredients = settings.startup["angels-return-ingredients"]
if return_ingredients and return_ingredients.value then
  angelsmods.functions.AI.add_minable_results()
  angelsmods.functions.OV.execute()
end
