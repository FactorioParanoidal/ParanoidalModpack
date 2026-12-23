-- Shared OV entry point used by Refining, Petrochem, Smelting, Bio and the
-- pack. Preserve the order of the public passes: substitutions, recipe
-- patches, technologies, then entities. No prototype is cached between calls.
local RB = require("prototypes.recipe-builder")
local recipe_icons = require("prototypes.override-icons")
require("prototypes.angels-functions")
local OV = {}
local apply_technologies = require("prototypes.override-technology")(OV)
require("prototypes.override-barrels")(OV)

local patches, categories, disabled = {}, {}, {}
local replacements, fluids, icons = {}, {}, {}
local entity_types = {
  "assembling-machine", "mining-drill", "lab", "furnace", "offshore-pump", "pump", "rocket-silo",
  "radar", "beacon", "boiler", "generator", "solar-panel", "accumulator", "reactor", "electric-pole",
  "wall", "gate", "resource",
}
local function names(arg)
  if type(arg) == "table" then return arg end
  return {arg}
end

local function patch_for(name)
  local patch = patches[name]
  if not patch then
    patch = {name = name}
    patches[name] = patch
  end
  return patch
end

-- Each directive belongs to the queue, not the caller's possibly reused
-- catalogue. Operations within a bill are deliberately sequential, including
-- a later '!!' clear. Scalar fields, including false, are last-writer-wins.
local function append(patch, field, operation)
  local rows = patch[field] or {}
  rows[#rows + 1] = table.deepcopy(operation)
  patch[field] = rows
end
function OV.patch_recipes(list)
  for _, source in pairs(list) do
    if source.name then
      local patch = patch_for(source.name)
      for key, value in pairs(source) do
        if key == "ingredients" or key == "results" then
          for _, op in ipairs(value) do append(patch, key, op) end
        elseif key ~= "name" then
          patch[key] = type(value) == "table" and table.deepcopy(value) or value
        end
      end
    end
  end
end
function OV.modify_input(name, row) append(patch_for(name), "ingredients", row) end
function OV.modify_output(name, row) append(patch_for(name), "results", row) end
function OV.remove_input(name, items)
  for _, id in pairs(names(items)) do OV.modify_input(name, {id, 0}) end
end
function OV.remove_output(name, items)
  for _, id in pairs(names(items)) do OV.modify_output(name, {id, 0}) end
end
function OV.hide_recipe(targets)
  for _, name in pairs(names(targets)) do
    local patch = patch_for(name)
    patch.hidden, patch.localised_name = true, {"item-name.angels-void"}
  end
end
function OV.disable_recipe(targets)
  for _, name in pairs(names(targets)) do
    patch_for(name).enabled, disabled[name] = false, true
    OV.hide_recipe(name)
  end
end
local function category_change(targets, category, add)
  for _, name in pairs(names(targets)) do
    local edits = categories[name] or {}
    edits[category] = add
    categories[name] = edits
  end
end
function OV.add_additional_category(targets, category) category_change(targets, category, true) end
function OV.remove_additional_category(targets, category) category_change(targets, category, false) end

function OV.global_replace_icon(old, new) recipe_icons.queue(icons, old, new) end

-- Target existence is evaluated when the batch is flushed. A tool, rail
-- planner or module is an item too. Never reinterpret an item-to-item
-- substitution as a fluid conversion simply because both IDs also name fluids.
local function item_exists(id)
  if data.raw.item[id] then return true end
  for kind in pairs(defines.prototypes.item) do
    if data.raw[kind] and data.raw[kind][id] then return true end
  end
  return false
end
function OV.global_replace_item(old, new)
  for _, name in pairs(names(old)) do replacements[name] = new end
end
function OV.copy_item_properties(from, to)
  local source, target = data.raw.item[from], data.raw.item[to]
  if not (source and target) then return end
  target.localised_name = {"item-name." .. source.name}
  target.icon, target.icon_size = source.icon, source.icon_size
  target.icons = source.icons and table.deepcopy(source.icons)
  target.pictures = source.pictures and table.deepcopy(source.pictures)
  target.subgroup, target.order = source.subgroup, source.order
end
function OV.converter_fluid(old, new)
  if old == new or not (data.raw.fluid[old] and data.raw.fluid[new]) then return end
  fluids[old] = new
  angelsmods.functions.hide_fluid(old)
end

local function change_categories(recipe, edits)
  local current = recipe.categories or {"crafting"}
  local list, seen = {}, {}
  for i, category in ipairs(current) do
    if not seen[category] and (i == 1 or edits[category] ~= false) then
      list[#list + 1], seen[category] = category, true
    end
  end
  for category, add in pairs(edits) do
    if add and not seen[category] and data.raw["recipe-category"][category] then
      list[#list + 1] = category
    end
  end
  -- A removed category can have been replaced by another of the same length.
  if #list == #current then
    local changed = false
    for i, category in ipairs(list) do if current[i] ~= category then changed = true; break end end
    if not changed then return end
  end
  recipe.categories = list
end

local function renamed(row, new)
  local copy = table.deepcopy(row)
  if copy.name then copy.name = new else copy[1] = new end
  return copy
end

-- Global substitutions are simultaneous. Avoid reconstructing every bill in
-- every OV phase: a row carrying no alias need not even have a private copy.
local function replace_rows(recipe, field, aliases)
  local source = recipe[field]
  if not source then return end
  local changed = false
  for _, row in ipairs(source) do
    local map = aliases[row.type or "item"]
    if map and map[row.name or row[1]] then changed = true; break end
  end
  if not changed then return end
  local ingredients = field == "ingredients"
  local rows, seen = {}, {item = {}, fluid = {}}
  local primary = recipe.main_product
  for _, row in ipairs(source) do
    local kind, name = row.type or "item", row.name or row[1]
    local new = aliases[kind][name]
    local key = new or name
    local previous = seen[kind][key]
    if new then
      row = renamed(row, new)
      if not ingredients and name == recipe.main_product then primary = new end
    end
    if previous and previous.original ~= name and RB.same_alias(previous.row, row, ingredients) then
      -- Historical alias precedence is last input / first identical product,
      -- not addition. Independent rolls and distinct yield rows stay separate.
      if ingredients then rows[previous.index], previous.row = row, row end
    elseif previous and ingredients and previous.original ~= name then
      -- A distinct port, temperature or return rule cannot be silently lost.
      -- Leave the entire bill attached. A result-only conversion would
      -- produce a different material from an unconverted input recipe.
      log("Angel's: incompatible input aliases in " .. recipe.name .. ": " .. key)
      return false
    else
      rows[#rows + 1] = row
      seen[kind][key] = {original = name, row = row, index = #rows}
    end
  end
  recipe[field] = rows
  if not ingredients then recipe.main_product = primary end
end

local function replace_entity_items(kind, aliases)
  local entities = data.raw[kind]
  if not entities then return end
  for name, entity in pairs(entities) do
    local upgrade = entity.next_upgrade and aliases.item[entity.next_upgrade]
    if upgrade and upgrade ~= name and entities[upgrade] then
      angelsmods.functions.set_next_upgrade(kind, name, upgrade)
    end
    local original = entity.minable
    if original then
      local result = original.result and aliases.item[original.result]
      local fluid = original.required_fluid and aliases.fluid[original.required_fluid]
      local copy
      if result or fluid then
        copy = table.deepcopy(original)
        copy.result, copy.required_fluid = result or original.result, fluid or original.required_fluid
      end
      for i, product in ipairs(original.results or {}) do
        local alias = aliases[product.type or "item"][product.name or product[1]]
        if alias then
          copy = copy or table.deepcopy(original)
          local row = copy.results[i]
          if row.name then row.name = alias else row[1] = alias end
        end
      end
      if copy then entity.minable = copy end
    end
  end
end

function OV.execute()
  -- The old generic API also accepts fluid IDs. An explicit converter owns
  -- only the fluid, even in a mod with an item of exactly the same name.
  local raw, items = data.raw, {}
  for old, new in pairs(replacements) do
    if old ~= new then
      local target_item = item_exists(new)
      if raw.fluid[new] and (not target_item or (raw.fluid[old] and not item_exists(old))) then
        fluids[old] = fluids[old] or new
      elseif target_item then
        items[old] = new
      else
        log("Angel's: skipping absent material replacement " .. old .. " -> " .. new)
      end
    end
  end
  local aliases = {item = items, fluid = fluids}
  local materials, image = next(items) or next(fluids), next(icons)
  if materials or image then
    for _, recipe in pairs(raw.recipe) do
      if materials and replace_rows(recipe, "ingredients", aliases) ~= false then
        replace_rows(recipe, "results", aliases)
      end
      if image then recipe_icons.apply(recipe, icons) end
    end
  end
  for name, edits in pairs(categories) do
    local recipe = raw.recipe[name]
    if recipe then change_categories(recipe, edits) end
  end
  if next(patches) then RB.patch(patches) end
  apply_technologies(disabled, items, fluids)
  if materials then
    for _, kind in ipairs(entity_types) do replace_entity_items(kind, aliases) end
  end
  patches, categories, disabled = {}, {}, {}
  replacements, fluids, icons = {}, {}, {}
end
return OV
