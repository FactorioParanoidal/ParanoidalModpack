-- A research edge is meaningful only if the corresponding recipe actually
-- contains the item. These helpers are independent of the steam startup switch.
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local M = {}
local function dependency(owner, required)
  if required and raw.technology[owner] and raw.technology[required] then tech.add_prerequisite(owner, required) end
end
local function uses(recipe, item)
  for _, row in ipairs(recipe.ingredients or {}) do
    if (row.type or 'item') == 'item' and (row.name or row[1]) == item then return true end
  end
  return false
end

function M.replace(name, old, target, required, owner)
  local recipe = raw.recipe[name]
  if not recipe or not raw.item[target] then return false end
  if not api.replace_ingredient(name, old, target, 'item') and not uses(recipe, target) then return false end
  dependency(owner or name, required)
  return true
end

function M.add(name, target, amount, required, owner)
  if not (raw.recipe[name] and raw.item[target]) then return false end
  if not api.add_ingredient(name, {type = 'item', name = target, amount = amount}) then return false end
  dependency(owner or name, required)
  return true
end

-- A smaller bill of advanced material replaces the entire old row. Only
-- publish the new list once its quantity and any existing row can be merged.
function M.exchange(name, old, target, amount, required, owner)
  local recipe = raw.recipe[name]
  if not recipe or old == target or not raw.item[target] then return false end
  if not uses(recipe, old) then
    if not uses(recipe, target) then return false end
  else
    local list = api.prepare_changes(recipe, {
      {'add', {type = 'item', name = target, amount = amount}}, {'remove', old, 'item'},
    })
    if not list then return false end
    recipe.ingredients = list
  end
  dependency(owner or name, required)
  return true
end
return M
