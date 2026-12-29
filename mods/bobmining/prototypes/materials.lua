-- One supplier can replace several parts of a drill. Only select item
-- slots still present in the bill; a foreign fluid of the same ID is not a
-- match. Prepare all selected substitutions before publishing the gate.
local raw, api = data.raw, bobmods.lib.recipe

-- A single replacement needs neither a material index nor a transaction
-- list. An already converted row only counts if no original row remains:
-- failure to combine both quantities must not add the research gate.
local function single(name, recipe, old, new)
  if not raw.item[new] or not recipe.ingredients then return false end
  local converted = false
  for _, row in ipairs(recipe.ingredients) do
    if (row.type or "item") == "item" then
      local id = row.name or row[1]
      if id == old then return api.replace_ingredient(name, old, new, "item") or nil end
      if id == new then converted = true end
    end
  end
  return converted
end

local function group(recipe, ...)
  local present, changes, used = nil, nil, false
  for i = 1, select("#", ...), 2 do
    local old, new = select(i, ...)
    if raw.item[new] then
      if not present then
        present = {}
        for _, row in ipairs(recipe.ingredients or {}) do
          local id = row.name or row[1]
          if id and (row.type or "item") == "item" then present[id] = true end
        end
      end
      if present[old] then
        changes = changes or {}
        changes[#changes + 1] = {"replace", old, new}
      elseif present[new] then used = true end
    end
  end
  if not changes then return used end
  local inputs = api.prepare_changes(recipe, changes)
  if not inputs then return end
  recipe.ingredients = inputs
  return true
end

local function replace(name, technology, prerequisite, ...)
  local recipe = raw.recipe[name]
  if not recipe then return end
  if prerequisite then
    local gate = raw.technology[prerequisite]
    if not (raw.technology[technology] and gate) or gate.hidden or gate.enabled == false then return end
  end
  local used
  local old, new = ...
  if select("#", ...) == 2 and old ~= new then used = single(name, recipe, old, new)
  else used = group(recipe, ...) end
  if used == nil then return end
  if used and prerequisite then bobmods.lib.tech.add_prerequisite(technology, prerequisite) end
  return used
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
