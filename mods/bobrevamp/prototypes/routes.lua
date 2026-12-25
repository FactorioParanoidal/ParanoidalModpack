-- Producer checks are made when applying each route; do not cache visibility
-- across other mods' passes. A same-named item and fluid are different rows.
local raw = data.raw
local M = {}
function M.active(name)
  local t = raw.technology[name]
  if t and not t.hidden and t.enabled ~= false then return t end
end
function M.contains(rows, kind, name)
  for _, row in ipairs(rows or {}) do
    if (row.type or "item") == kind and (row.name or row[1]) == name and (row.amount or row[2] or row.amount_max or 0) > 0 then
      return true
    end
  end
  return false
end
function M.produces(name, kind, product)
  product = product or name
  local recipe = raw.recipe[name]
  return raw[kind][product] and recipe and not recipe.hidden and M.contains(recipe.results, kind, product)
end
function M.add_byproduct(recipe, product)
  if not recipe or not raw[product.type][product.name] or M.contains(recipe.results, product.type, product.name) then return end
  bobmods.lib.recipe.add_result(recipe.name, product)
end
return M
