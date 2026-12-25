-- Shared only by the two adjacent passes: category capture and capacity.
-- The later reciprocal energy policy intentionally uses a different predicate.
local function parts(entries, empty)
  local container, fluid, filled
  for _, entry in pairs(entries) do
    local name = entry.name or entry[1]
    if entry.type == "fluid" then
      if fluid then return end
      fluid = entry
    elseif empty[name] then
      if container then return end
      container = entry
    elseif name and name:sub(-7) == "-barrel" then
      if filled then return end
      filled = entry
    else
      return
    end
  end
  return container, fluid, filled
end

return function(recipe, empty)
  if not (recipe.ingredients and recipe.results) then return end
  local input, fluid, full = parts(recipe.ingredients, empty)
  if input and fluid and not full then
    local other, byproduct, filled = parts(recipe.results, empty)
    if filled and not other and not byproduct then return true, input, fluid, filled end
  elseif full and not input and not fluid then
    local container, output, other = parts(recipe.results, empty)
    if container and output and not other then return false, container, output, full end
  end
end
