local CF = clowns.functions
local OV = mods["angelsrefining"] and angelsmods.functions.OV or CF

-- A copied recipe or technology may still share its arrays with its source.
-- Detach only on a real change; unchanged rows are never modified in place.
local function detach(owner, field)
  local copy = {}
  for key, value in pairs(owner[field] or {}) do copy[key] = value end
  owner[field] = copy
  return copy
end

local fields = {ing = "ingredients", ingredients = "ingredients", res = "results", results = "results"}
local function entries(name, kind)
  local recipe = type(name) == "string" and data.raw.recipe[name]
  local field = fields[kind]
  if recipe and field then return recipe[field], recipe, field end
end

local function remove_matching(owner, field, matches)
  local rows = owner and owner[field]
  if not rows then return end
  local copy
  for i = #rows, 1, -1 do
    if matches(rows[i]) then
      copy = copy or detach(owner, field)
      table.remove(copy, i)
    end
  end
end

-- A string is a rename (keep quantity, temperature and catalyst metadata).
-- A complete specification replaces the entry, not every alias of that table.
function CF.replace_ing(name, old, new, kind)
  local list, owner, field = entries(name, kind)
  if not list or type(old) ~= "string" then return end
  local copy
  local rename = type(new) == "string"
  if not rename and (type(new) ~= "table" or not (new.name or new[1])) then return end
  local replacement = rename and new or (new.name or new[1])
  if rename and replacement == old then return end
  for i, item in ipairs(list) do
    if (item.name or item[1]) == old then
      local entry = table.deepcopy(rename and item or new)
      if rename then entry[entry.name and "name" or 1] = replacement end
      copy = copy or detach(owner, field)
      copy[i] = entry
    end
  end
  if copy and field == "results" and owner.main_product == old then owner.main_product = replacement end
end

function CF.add_to_table(name, new, kind)
  local list, owner, field = entries(name, kind)
  if list and type(new) == "table" then
    local copy = detach(owner, field)
    copy[#copy + 1] = table.deepcopy(new)
  end
end

function CF.remove_res(name, to_rem, kind)
  local _, owner, field = entries(name, kind)
  remove_matching(owner, field, function(row) return (row.name or row[1]) == to_rem end)
end

-- A productivity effect can also name a recipe; it is not an unlock.
function CF.remove_unlock(techname, recipe)
  remove_matching(data.raw.technology[techname], "effects", function(effect)
    return effect.type == "unlock-recipe" and effect.recipe == recipe
  end)
end

-- A whole family is appended in registration order using one private list.
-- An existing effect (including its optional display fields) stays in place.
function CF.add_unlocks(techname, recipes, source)
  local tech = data.raw.technology[techname]
  if not tech then return end
  local donor = source and data.raw.technology[source]
  local original = {}
  if donor then
    for _, effect in ipairs(donor.effects or {}) do
      if effect.type == "unlock-recipe" and not original[effect.recipe] then original[effect.recipe] = effect end
    end
  end
  local present, effects, transferred = {}, nil, {}
  for _, effect in ipairs(tech.effects or {}) do
    if effect.type == "unlock-recipe" then present[effect.recipe] = true end
  end
  for _, recipe in ipairs(recipes) do
    if not present[recipe] and (not source or data.raw.recipe[recipe]) then
      effects = effects or detach(tech, "effects")
      effects[#effects + 1] = original[recipe] and table.deepcopy(original[recipe])
        or {type = "unlock-recipe", recipe = recipe}
      present[recipe] = true
    end
    -- Move only a published unlock, never an effect that merely names the
    -- same recipe. Respect queued Petrochem removals at the next OV boundary.
    if donor and donor ~= tech and present[recipe] and data.raw.recipe[recipe] and not transferred[recipe] then
      transferred[recipe] = true
      if OV ~= CF then OV.remove_unlock(source, recipe) end
    end
  end
  if next(transferred) then
    local kept = {}
    for _, effect in ipairs(donor.effects or {}) do
      if effect.type ~= "unlock-recipe" or not transferred[effect.recipe] then kept[#kept + 1] = effect end
    end
    donor.effects = kept
  end
end

function CF.add_unlock(techname, recipe)
  CF.add_unlocks(techname, {recipe})
end

function CF.remove_prereq(techname, prereq)
  remove_matching(data.raw.technology[techname], "prerequisites", function(name) return name == prereq end)
end

function CF.add_prereq(techname, prereq)
  local tech = data.raw.technology[techname]
  if not tech or not prereq or techname == prereq or not data.raw.technology[prereq] then return end
  for _, name in ipairs(tech.prerequisites or {}) do if name == prereq then return end end
  local parents = detach(tech, "prerequisites")
  parents[#parents + 1] = prereq
end

function CF.pre_req_repl(techname, old_tech, new_tech1, new_tech2)
  local techs = data.raw.technology
  if not techs[techname] or not techs[new_tech1] or (new_tech2 and not techs[new_tech2]) then return end
  if techname == new_tech1 or techname == new_tech2 then return end
  if old_tech ~= new_tech1 and old_tech ~= new_tech2 then OV.remove_prereq(techname, old_tech) end
  OV.add_prereq(techname, new_tech1)
  if new_tech2 and new_tech2 ~= new_tech1 then OV.add_prereq(techname, new_tech2) end
end
