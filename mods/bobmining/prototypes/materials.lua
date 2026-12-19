-- Material choices are conditional on the supplier, not on all of Bob's Metals.
-- Each technology gets its material prerequisite at most once per group.
local function replace(recipe, technology, prerequisite, ...)
  local found = false
  for i = 1, select("#", ...), 2 do
    local old, new = select(i, ...)
    if data.raw.item[new] then
      bobmods.lib.recipe.replace_ingredient(recipe, old, new)
      found = true
    end
  end
  if found and prerequisite and data.raw.technology[prerequisite] then
    bobmods.lib.tech.add_prerequisite(technology, prerequisite)
  end
end

local function drills(area)
  local recipe = area and "bob-area-mining-drill-" or "bob-mining-drill-"
  local function tech(i) return area and "bob-area-drills-" .. i or "bob-drills-" .. (i + 1) end
  replace(recipe .. 1, tech(1), nil, "iron-gear-wheel", "bob-steel-gear-wheel")
  replace(recipe .. 2, tech(2), "bob-cobalt-processing",
    "steel-plate", "bob-cobalt-steel-alloy", "iron-gear-wheel", "bob-cobalt-steel-gear-wheel")
  replace(recipe .. 3, tech(3), "bob-titanium-processing", "steel-plate", "bob-titanium-plate")
  replace(recipe .. 3, tech(3), "bob-brass-processing", "iron-gear-wheel", "bob-brass-gear-wheel")
  replace(recipe .. 4, tech(4), "bob-advanced-processing-unit", "processing-unit", "bob-advanced-processing-unit")
  replace(recipe .. 4, tech(4), "bob-tungsten-processing",
    "steel-plate", "tungsten-carbide", "iron-gear-wheel", "bob-tungsten-gear-wheel")
end

return { replace = replace, drills = drills }
