-- Angel's technology queue. OV.execute is the phase boundary: take all
-- decisions against the live prototypes, not against an earlier batch's lists.
local function names(arg)
  if type(arg) == "table" then return arg end
  return {arg}
end

local function patch_fields(target, patch)
  for key, value in pairs(patch) do
    if type(value) == "table" then
      local branch = type(target[key]) == "table" and table.deepcopy(target[key]) or {}
      patch_fields(branch, value)
      target[key] = branch
    elseif value == "set_to_nil" then
      target[key] = nil
    elseif value ~= "do_not_modify" then
      target[key] = value
    end
  end
end

-- Only copy an effect array when the owner actually loses or gains a row.
-- An explicitly disabled recipe wins over a stale add in this batch.
local function unlocks(tech, changes, disabled)
  local original, kept, present = tech.effects or {}, nil, changes and {}
  for i, effect in ipairs(original) do
    if effect.type == "unlock-recipe" and effect.recipe then
      local name = effect.recipe
      if disabled[name] or (changes and (changes[name] == false or (changes[name] and present[name]))) then
        if not kept then
          kept = {}
          for j = 1, i - 1 do kept[j] = original[j] end
        end
      else
        if present then present[name] = true end
        if kept then kept[#kept + 1] = effect end
      end
    elseif kept then kept[#kept + 1] = effect end
  end
  if changes then
    for name, add in pairs(changes) do
      if add and not disabled[name] and not present[name] and data.raw.recipe[name] then
        if not kept then
          kept = {}
          for j, effect in ipairs(original) do kept[j] = effect end
        end
        kept[#kept + 1] = {type = "unlock-recipe", recipe = name}
      end
    end
  end
  if kept then tech.effects = kept end
end

-- Resolve a whole replacement chain before hiding anything. A missing
-- destination or a cycle leaves the source in place, not a dangling gate.
local function replacements(aliases)
  local result = {}
  for name in pairs(aliases) do
    local current, seen = name, {}
    while aliases[current] and not seen[current] do
      seen[current] = true
      current = aliases[current]
    end
    if not seen[current] and data.raw.technology[current] then result[name] = current end
  end
  return result
end

local function prerequisites(tech, changes, aliases)
  local previous, seen, list = tech.prerequisites or {}, {[tech.name] = true}, {}
  local function insert(name, explicit)
    local destination = aliases[name] or name
    if seen[destination] then return end
    if changes and (changes[name] == false or changes[destination] == false) then return end
    if explicit and not data.raw.technology[destination] then return end
    seen[destination], list[#list + 1] = true, destination
  end
  for _, name in ipairs(previous) do insert(name) end
  if changes then
    for name, add in pairs(changes) do if add then insert(name, true) end end
  end
  if #list == #previous then
    local changed = false
    for i, name in ipairs(list) do if name ~= previous[i] then changed = true; break end end
    if not changed then return end
  end
  tech.prerequisites = list
end

-- TechnologyUnit.ingredients uses ResearchIngredient tuples, not Recipe
-- ingredients. A replacement price supersedes the destination's old price;
-- one explicit per-technology override takes precedence over both.
local function science_rows(rows, changes, aliases, items)
  local remove, ordered, quantities, explicit = {}, {}, {}, {}
  for _, row in ipairs(rows) do
    local replacement = aliases[row[1] or row.name]
    if replacement and replacement.remove then
      for _, name in ipairs(replacement.remove) do remove[name] = true end
    end
  end
  local function insert(name, count, priority)
    local id = items[name] or name
    -- An explicit removal of the final ID applies even when this row came
    -- through a different alias. Explicit edits outrank global replacements.
    if changes and changes[id] == 0 then return end
    if not quantities[id] then ordered[#ordered + 1] = id end
    if not explicit[id] or priority >= explicit[id] then
      quantities[id], explicit[id] = count, priority
    end
  end
  for _, row in ipairs(rows) do
    local name, count = row[1] or row.name, row[2] or row.amount
    if not remove[name] and not (changes and changes[name] == 0) then
      local replacement = aliases[name]
      if replacement then name, count = replacement.add, replacement.amount end
      insert(name, count, replacement and 1 or 0)
    end
  end
  for name, count in pairs(changes or {}) do
    if count > 0 then insert(name, count, items[name] and 2 or 3) end
  end
  local result = {}
  for i, name in ipairs(ordered) do result[i] = {name, quantities[name]} end
  return result
end

local function update_unit(tech, change, packs, items)
  local difficulty = change and change.difficulty
  if difficulty and difficulty.type then
    tech.unit, tech.research_trigger = nil, table.deepcopy(difficulty)
    return
  end
  local current = tech.unit
  if not (current or difficulty) then return end
  local original = current and current.ingredients or {}
  local edits = change and change.packs
  local need = edits ~= nil
  if not need then
    for _, row in ipairs(original) do
      local id = row[1] or row.name
      if packs[id] or items[id] then need = true; break end
    end
  end
  if not (need or difficulty) then return end
  local ingredients = need and science_rows(original, edits, packs, items) or original
  -- Never publish an empty packet after removing the last pack or trying
  -- to replace a trigger with a numerical cost but no source of science.
  if not ingredients[1] then return end
  local updated = {}
  for field, value in pairs(current or {}) do updated[field] = value end
  updated.ingredients = need and ingredients or table.deepcopy(ingredients)
  if difficulty then
    if difficulty.time then updated.time = difficulty.time end
    if difficulty.amount then updated.count, updated.count_formula = difficulty.amount, nil end
    if not updated.time or not (updated.count or updated.count_formula) then return end
    tech.research_trigger = nil
  end
  tech.unit = updated
end

-- A mine-entity trigger refers to an entity ID, not to the result item. A
-- same-named substitute (e.g. a plate) need not be an entity at all.
local function entity_alias(id, items)
  local renamed = items[id]
  if renamed then
    for kind in pairs(defines.prototypes.entity) do
      if data.raw[kind] and data.raw[kind][renamed] then return renamed end
    end
  end
  return id
end

local function trigger_aliases(tech, items, fluids)
  local trigger = tech.research_trigger
  if not trigger then return end
  local kind = trigger.type
  if kind == "mine-entity" then
    -- Preserve the single-entity form until its owner normalises it.
    if not trigger.entities and trigger.entity then
      local target = trigger.entity
      local id = type(target) == "table" and target.name or target
      local replacement = entity_alias(id, items)
      if id and replacement ~= id then
        local copy = table.deepcopy(trigger)
        if type(target) == "table" then copy.entity.name = replacement else copy.entity = replacement end
        tech.research_trigger = copy
      end
      return
    end
    local list, seen, changed = {}, {}, false
    for _, id in ipairs(trigger.entities or {}) do
      local name = entity_alias(id, items)
      if name ~= id then changed = true end
      if not seen[name] then list[#list + 1], seen[name] = name, true end
    end
    if changed then
      local copy = table.deepcopy(trigger)
      copy.entities = list
      tech.research_trigger = copy
    end
    return
  end
  local key, aliases
  if kind == "build-entity" or kind == "capture-spawner" then
    local target = trigger.entity
    local id = type(target) == "table" and target.name or target
    if not id then return end -- capture any spawner
    local replacement = entity_alias(id, items)
    if replacement == id then return end
    if kind == "capture-spawner" and not (data.raw["unit-spawner"] and data.raw["unit-spawner"][replacement]) then return end
    local copy = table.deepcopy(trigger)
    if type(target) == "table" then copy.entity.name = replacement else copy.entity = replacement end
    tech.research_trigger = copy
    return
  elseif kind == "craft-item" or kind == "send-item-to-orbit" then key, aliases = "item", items
  elseif kind == "craft-fluid" then key, aliases = "fluid", fluids
  else return end
  local target = trigger[key]
  local id = type(target) == "table" and target.name or target
  if aliases[id] then
    local copy = table.deepcopy(trigger)
    if type(target) == "table" then copy[key].name = aliases[id] else copy[key] = aliases[id] end
    tech.research_trigger = copy
  end
end

local function difficulty_spec(kind, subject, amount)
  if kind == "unit" then return {time = subject, amount = amount} end
  local trigger = {type = kind}
  if kind == "craft-item" then trigger.item, trigger.count = subject, amount
  elseif kind == "craft-fluid" then trigger.fluid, trigger.amount = subject, amount
  elseif kind == "mine-entity" then trigger.entities = names(subject)
  elseif kind == "send-item-to-orbit" then trigger.item = subject
  elseif kind == "capture-spawner" or kind == "build-entity" then trigger.entity = subject
  elseif kind ~= "create-space-platform" then return end
  return trigger
end

return function(OV)
  local changes, aliases, pack_aliases = {}, {}, {}
  local function change(name)
    local entry = changes[name] or {}
    changes[name] = entry
    return entry
  end
  local function toggle(targets, field, keys, value)
    for _, name in pairs(names(targets)) do
      local entry = change(name)
      local list = entry[field] or {}
      for _, id in pairs(names(keys)) do list[id] = value end
      entry[field] = list
    end
  end
  function OV.add_unlock(tech, recipe) toggle(tech, "unlocks", recipe, true) end
  function OV.remove_unlock(tech, recipe) toggle(tech, "unlocks", recipe, false) end
  function OV.add_prereq(tech, parent) toggle(tech, "prereqs", parent, true) end
  function OV.remove_prereq(tech, parent) toggle(tech, "prereqs", parent, false) end
  function OV.global_replace_technology(old, new) aliases[old] = new end
  function OV.disable_technology(targets)
    for _, name in pairs(names(targets)) do change(name).disabled = true end
  end
  function OV.set_special_technology_override(targets, spec)
    for _, name in pairs(names(targets)) do change(name).override = table.deepcopy(spec) end
  end
  function OV.global_replace_science_packs(old, secondary, new, amount)
    pack_aliases[old] = {add = new, amount = amount or 1, remove = secondary and table.deepcopy(names(secondary))}
  end
  function OV.set_science_pack(targets, packs, amounts)
    for _, name in pairs(names(targets)) do
      local entry = change(name)
      entry.packs = entry.packs or {}
      for index, pack in pairs(names(packs)) do
        local amount = amounts
        if type(amounts) == "table" then amount = amounts[index] end
        entry.packs[pack] = amount or 1
      end
    end
  end
  function OV.remove_science_pack(tech, packs) OV.set_science_pack(tech, packs, 0) end
  function OV.set_research_difficulty(targets, subject, amount, kind)
    for _, name in pairs(names(targets)) do
      local current = data.raw.technology[name]
      local trigger = current and current.research_trigger
      local mode = kind or (type(subject) ~= "number" and trigger and trigger.type) or "unit"
      local spec = difficulty_spec(mode, subject, amount)
      if spec then change(name).difficulty = table.deepcopy(spec) end
    end
  end

  return function(disabled, items, fluids)
    local replaced = replacements(aliases)
    local global_prereqs, global_effects = next(replaced), next(disabled)
    local global_units = next(pack_aliases) or next(items)
    local triggers = next(items) or next(fluids)
    local function apply(name, tech)
      if not tech then return end
      local edit = changes[name]
      if replaced[name] or (edit and edit.disabled) then tech.enabled, tech.hidden = false, true end
      if (global_effects and tech.effects) or (edit and edit.unlocks) then
        unlocks(tech, edit and edit.unlocks, disabled)
      end
      if (global_prereqs and tech.prerequisites) or (edit and edit.prereqs) then
        prerequisites(tech, edit and edit.prereqs, replaced)
      end
      local special = edit and edit.override
      if type(special) == "string" then tech[special] = not tech[special]
      elseif special then patch_fields(tech, special) end
      if global_units or (edit and (edit.packs or edit.difficulty)) then update_unit(tech, edit, pack_aliases, items) end
      if triggers then trigger_aliases(tech, items, fluids) end
    end
    if global_effects or global_prereqs or global_units or triggers then
      for name, tech in pairs(data.raw.technology) do apply(name, tech) end
    else
      for name in pairs(changes) do apply(name, data.raw.technology[name]) end
    end
    changes, aliases, pack_aliases = {}, {}, {}
  end
end
