local M = {}

function M.insert_unique(list, value)
  for _, entry in ipairs(list) do if entry == value then return false end end
  list[#list + 1] = value
  return true
end

function M.prerequisite(technology, prerequisite)
  local target = assert(data.raw.technology[technology], "Не найдена авиационная технология: " .. technology)
  assert(data.raw.technology[prerequisite], "Не найдена необходимая технология: " .. prerequisite)
  local list = table.deepcopy(target.prerequisites or {})
  if M.insert_unique(list, prerequisite) then target.prerequisites = list end
end

function M.remove_prerequisite(technology, prerequisite)
  local target = data.raw.technology[technology]
  if not (target and target.prerequisites) then return end
  local list = table.deepcopy(target.prerequisites)
  for i = #list, 1, -1 do if list[i] == prerequisite then table.remove(list, i) end end
  if #list ~= #target.prerequisites then target.prerequisites = list end
end

function M.material_gate(technology, candidates)
  for _, name in ipairs(candidates) do
    local provider = data.raw.technology[name]
    if provider and not provider.hidden and provider.enabled ~= false then
      M.prerequisite(technology, name)
      return
    end
  end
  log("Aircraft: no known technology gate for material used by " .. technology)
end

-- A compatibility mod may have copied the recipe without detaching its
-- ingredients. Change one private bill and publish it only after the split.
function M.replace_ingredient(recipe, old, replacement, part)
  local source, target
  for i, ingredient in ipairs(recipe.ingredients or {}) do
    if (ingredient.type or "item") == "item" then
      local name = ingredient.name or ingredient[1]
      if name == old then source = i end
      if name == replacement then target = i end
    end
  end
  -- Another frame provider can replace the entire bill. A missing source
  -- is not evidence that the new material was actually installed.
  if not source then return target ~= nil end
  local ingredients = table.deepcopy(recipe.ingredients)
  local function named(entry)
    entry.name, entry.amount, entry.type = entry.name or entry[1], entry.amount or entry[2], "item"
    entry[1], entry[2] = nil, nil
    return entry
  end
  local row = named(ingredients[source])
  local amount = part or row.amount
  local ignored = row.ignored_by_stats or 0
  if part then
    if part <= 0 or row.amount <= part then return target ~= nil end
    row.amount = row.amount - part
    if ignored > 0 then
      row.ignored_by_stats = math.min(ignored, row.amount)
      ignored = ignored - row.ignored_by_stats
    end
  end
  if target then
    local existing = named(ingredients[target])
    -- Preserve both inputs if there is no lossless combined row. The
    -- existing replacement still requires its own technology in this case.
    local function compatible(left, right)
      for key, value in pairs(left) do
        if key ~= "name" and key ~= "amount" and key ~= "ignored_by_stats" and value ~= right[key] then return false end
      end
      return true
    end
    if not compatible(row, existing) or not compatible(existing, row) or existing.amount + amount > 65535 then return true end
    existing.amount = existing.amount + amount
    if ignored > 0 then existing.ignored_by_stats = (existing.ignored_by_stats or 0) + ignored end
    if not part then table.remove(ingredients, source) end
  elseif part then
    local split = table.deepcopy(row)
    split.name, split.amount = replacement, amount
    if split.ignored_by_stats then split.ignored_by_stats = ignored end
    ingredients[#ingredients + 1] = split
  else
    row.name = replacement
  end
  recipe.ingredients = ingredients
  return true
end

-- Publish one detached price per edit. A trigger supplied by a compatibility
-- mod is not a research unit and must not coexist with a generated unit.
function M.unit(technology)
  if not technology or technology.research_trigger then return end
  local unit = technology.unit
  if unit and unit.ingredients and unit.ingredients[1] then return table.deepcopy(unit) end
end

function M.science(unit, name)
  for _, pack in ipairs(unit.ingredients) do
    if (pack.name or pack[1]) == name then return end
  end
  unit.ingredients[#unit.ingredients + 1] = {name, 1}
end

function M.carbon_cost(source, carbon)
  if not carbon or carbon.research_trigger then return end
  local unit = M.unit(source)
  if unit and unit.count and not unit.count_formula and unit.count > 0 and unit.count < 2 ^ 63 then
    unit.count = unit.count * 2
  elseif unit and not unit.count and type(unit.count_formula) == "string" and unit.count_formula ~= "" then
    -- Both aircraft IDs are unnumbered and begin at level one.
    unit.count_formula = "2*(" .. unit.count_formula .. ")"
  else
    -- Keep the carbon variant's own bill if its donor switched to a trigger.
    unit = M.unit(carbon)
    if not unit then return end
  end
  M.science(unit, "agricultural-science-pack")
  M.science(unit, "space-science-pack")
  carbon.unit = unit
end

return M
