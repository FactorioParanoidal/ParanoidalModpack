-- Angel's intermediate updates use the native 2.1 generator. Paranoidal's
-- later choice of decomposition vs self-recycling is a separate decision.
local M = {}
local function reverse_route(recipe)
  for _, name in ipairs(recipe.categories or {}) do
    if name == "recycling" or name == "recycling-or-hand-crafting" then return true end
  end
end

local function generated_pair(recipe, item)
  if not recipe then return true end
  if not recipe.categories or recipe.categories[1] ~= "recycling" then return false end
  for _, category in ipairs(recipe.categories) do if category ~= "recycling" then return false end end
  local input = recipe.ingredients
  return input and #input == 1 and (input[1].type or "item") == "item"
    and (input[1].name or input[1][1]) == item and (input[1].amount or input[1][2]) == 1
end

-- The output, not the name of the source recipe, determines the ID the
-- engine generator writes. Never run it against an occupied mixed route.
local function product(recipe)
  if recipe.auto_recycle == false or reverse_route(recipe) then return end
  local item
  for _, row in ipairs(recipe.results or {}) do
    if (row.type or "item") == "item" then
      if item then return end
      local count = row.amount or row[2] or (row.amount_min == row.amount_max and row.amount_min)
      local shared = row.shared_probability
      if type(count) ~= "number" or count <= 0 or (shared and (shared.min ~= 0 or shared.max ~= 1))
          or (row.independent_probability or 1) ~= 1 or (row.probability or 1) ~= 1
          or (row.extra_count_fraction or 0) ~= 0 then return end
      item = row.name or row[1]
    end
  end
  return item
end

local function item_named(name)
  if data.raw.item[name] then return data.raw.item[name] end
  for kind in pairs(defines.prototypes.item) do
    local bucket = data.raw[kind]
    if bucket and bucket[name] then return bucket[name] end
  end
end

local function update(list, self)
  if not mods.recycler then return end
  local native = require("__recycler__.recycling")
  local raw, touched, fresh = data.raw, {}, {}
  local tech = raw.technology.recycling
  local effects = tech and tech.effects
  local first = effects and #effects or 0
  for _, name in ipairs(list) do
    local recipe = raw.recipe[name]
    local output = self and name or (recipe and product(recipe))
    local item = output and item_named(output)
    if item and not item.parameter and item.auto_recycle ~= false then
      local key = output .. "-recycling"
      local old = raw.recipe[key]
      if generated_pair(old, output) then
        if self then native.generate_self_recycling_recipe(item)
        else native.generate_recycling_recipe(recipe) end
        local result = raw.recipe[key]
        if result and result ~= old then
          touched[key] = true
          if old then
            -- Updating a bill is not a request to change how it unlocks.
            result.enabled = old.enabled
          elseif result.enabled == false then
            fresh[#fresh + 1] = key
          end
        end
      end
    end
  end
  -- Recycler 2.1 captures its effects table at require time. Undo just the
  -- automatic appends in this call, never edit an earlier effect in place.
  -- Old pairs (including a pair owned by a different research) keep their
  -- original unlocks. Only new, locked pairs need a search of the live list.
  if effects then
    for i = #effects, first + 1, -1 do
      local effect = effects[i]
      if effect.type == "unlock-recipe" and touched[effect.recipe] then table.remove(effects, i) end
    end
  end
  if not (tech and fresh[1]) then return end
  local seen, current = {}, tech.effects or {}
  for _, effect in ipairs(current) do
    if effect.type == "unlock-recipe" then seen[effect.recipe] = true end
  end
  local updated
  for _, key in ipairs(fresh) do
    if not seen[key] then
      if not updated then
        updated = {}
        for i, effect in ipairs(current) do updated[i] = effect end
      end
      updated[#updated + 1] = {type = "unlock-recipe", recipe = key, hidden = true}
      seen[key] = true
    end
  end
  if updated then tech.effects = updated end
end
function M.recipes(list) update(list, false) end
function M.items(list) update(list, true) end
return M
