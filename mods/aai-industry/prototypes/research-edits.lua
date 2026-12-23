-- AAI data-stage technology helpers. No index survives the operation: a
-- subsequent phase or compatibility mod can replace an entire research tree.
local M = {}
local function names(value) return type(value) == "string" and {value} or value or {} end
local function membership(list)
  local result = {}
  for _, name in ipairs(names(list)) do result[name] = true end
  return result
end

-- Public low-level operation: the caller owns this array. The prototype
-- operations below instead detach arrays that can belong to another owner.
function M.remove_recipe_from_effects(effects, recipe)
  if not effects then return end
  for i = #effects, 1, -1 do
    local effect = effects[i]
    if effect.type == "unlock-recipe" and effect.recipe == recipe then table.remove(effects, i) end
  end
end

local function remove_unlocks(selection, moving)
  if not next(selection) then return end
  for _, technology in pairs(data.raw.technology) do
    local effects, kept = technology.effects, nil
    for i, effect in ipairs(effects or {}) do
      if effect.type == "unlock-recipe" and selection[effect.recipe] then
        if moving then
          local move = selection[effect.recipe]
          -- Keep the destination's own description/visibility if present,
          -- otherwise inherit the original effect rather than invent a new one.
          if not move.effect or (technology == move.owner and not move.own) then
            move.effect, move.own = effect, technology == move.owner
          end
        end
        if not kept then
          kept = {}
          for j = 1, i - 1 do kept[j] = effects[j] end
        end
      elseif kept then kept[#kept + 1] = effect end
    end
    if kept then technology.effects = kept end
  end
end

function M.remove_recipes_from_technologies(recipes)
  remove_unlocks(membership(recipes))
end

function M.enable_recipe(name)
  local recipe = data.raw.recipe[name]
  if not recipe then return end
  recipe.enabled = true
  remove_unlocks({[name] = true})
end

function M.disable_recipe(name)
  local recipe = data.raw.recipe[name]
  if recipe then recipe.enabled = false end
end

-- Each group is {owner, recipe or array}. Resolve repeated transfers in
-- declaration order: only the last *available* destination can own a recipe.
function M.lock_recipe_groups(groups)
  local technologies, recipes = data.raw.technology, data.raw.recipe
  local moves, last = {}, {}
  for _, group in ipairs(groups) do
    local owner = technologies[group[1]]
    if owner and not owner.hidden and owner.enabled ~= false then
      for _, name in ipairs(names(group[2])) do
        if recipes[name] then
          local move = {name = name, owner = owner}
          moves[#moves + 1], last[name] = move, move
        end
      end
    end
  end
  remove_unlocks(last, true)
  local changed = {}
  for _, move in ipairs(moves) do
    local name, owner = move.name, move.owner
    if last[name] == move then
      if not changed[owner] then
        local effects = {}
        for i, effect in ipairs(owner.effects or {}) do effects[i] = effect end
        owner.effects, changed[owner] = effects, true
      end
      owner.effects[#owner.effects + 1] = move.effect and table.deepcopy(move.effect) or {type = "unlock-recipe", recipe = name}
      recipes[name].enabled = false
    end
  end
end

function M.tech_lock_recipes(owner, recipes)
  M.lock_recipe_groups({{owner, recipes}})
end
function M.recipe_require_tech(recipe, owner)
  M.tech_lock_recipes(owner, recipe)
end

-- Check only the proposed edge's ancestor chain; other mods may already have
-- constructed unrelated cycles while their data phases are still in progress.
local function depends_on(parent, target)
  local queue, seen, index = {parent}, {[parent] = true}, 1
  while index <= #queue do
    local current = data.raw.technology[queue[index]]
    for _, name in ipairs(current and current.prerequisites or {}) do
      if name == target then return true end
      if not seen[name] then seen[name], queue[#queue + 1] = true, name end
    end
    index = index + 1
  end
  return false
end

function M.tech_add_prerequisites(name, parents)
  local technology = data.raw.technology[name]
  if not technology then return end
  local current = technology.prerequisites or {}
  local seen, additions = membership(current), nil
  for _, parent in ipairs(names(parents)) do
    if parent ~= name and not seen[parent] and data.raw.technology[parent] and not depends_on(parent, name) then
      additions = additions or table.deepcopy(current)
      additions[#additions + 1], seen[parent] = parent, true
    end
  end
  if additions then technology.prerequisites = additions end
end

local function remove_parents(technology, removed)
  local current = technology and technology.prerequisites
  if not current then return end
  local kept
  for i, parent in ipairs(current) do
    if removed[parent] then
      if not kept then
        kept = {}
        for j = 1, i - 1 do kept[j] = current[j] end
      end
    elseif kept then kept[#kept + 1] = parent end
  end
  if kept then technology.prerequisites = kept end
end
function M.tech_remove_prerequisites(name, parents)
  remove_parents(data.raw.technology[name], membership(parents))
end
function M.remove_prerequisites_from_all(parents)
  local removed = membership(parents)
  for _, technology in pairs(data.raw.technology) do remove_parents(technology, removed) end
end

function M.tech_set_count(name, count)
  local technology = data.raw.technology[name]
  local unit = technology and technology.unit
  if not unit or technology.research_trigger or unit.count_formula or unit.count == count then return end
  if type(count) ~= "number" or count <= 0 or count % 1 ~= 0 then return end
  local updated = table.deepcopy(unit)
  updated.count = count
  technology.unit = updated
end

-- Triggers have no unit. Do not turn them into pack research or mutate a
-- copied research's donor. Quantities of existing packs are not overwritten.
local function edit_packs(technology, packs, remove)
  local unit = technology and technology.unit
  if not (unit and unit.ingredients) or technology.research_trigger then return false end
  local changed, rows, seen = false, {}, {}
  for _, row in ipairs(unit.ingredients) do
    local name = row.name or row[1]
    if remove and packs[name] then
      changed = true
    else
      rows[#rows + 1] = row
      seen[name] = true
    end
  end
  if not remove then
    for _, name in ipairs(packs) do
      if not seen[name] then
        rows[#rows + 1] = {name, 1}
        seen[name], changed = true, true
      end
    end
  end
  if changed and #rows == 0 then return false end
  if changed then
    local updated = {}
    for key, value in pairs(unit) do updated[key] = value end
    updated.ingredients = table.deepcopy(rows)
    technology.unit = updated
  end
  return changed
end

function M.techs_add_ingredients(roots, ingredients, cascade)
  local queue, queued, children = {}, {}, nil
  local function enqueue(name)
    if not queued[name] then queued[name], queue[#queue + 1] = true, name end
  end
  for _, name in ipairs(names(roots)) do enqueue(name) end
  local packs, head = names(ingredients), 1
  while head <= #queue do
    local name = queue[head]
    if edit_packs(data.raw.technology[name], packs, false) and cascade then
      -- As before, only a new pack propagates to child research.
      if not children then
        children = {}
        for child, technology in pairs(data.raw.technology) do
          for _, parent in ipairs(technology.prerequisites or {}) do
            local list = children[parent] or {}
            list[#list + 1], children[parent] = child, list
          end
        end
      end
      for _, child in ipairs(children[name] or {}) do enqueue(child) end
    end
    head = head + 1
  end
end
function M.tech_add_ingredients(name, ingredients, cascade)
  M.techs_add_ingredients({name}, ingredients, cascade)
end
function M.tech_remove_ingredients(name, packs)
  edit_packs(data.raw.technology[name], membership(packs), true)
end
return M
