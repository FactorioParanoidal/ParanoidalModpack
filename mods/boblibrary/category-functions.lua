bobmods.lib.machine = bobmods.lib.machine or {}
local machine = bobmods.lib.machine
local private_list = require("private-list")

-- The two category families differ only in the prototype group and list field.
-- Resolve both IDs once for batch operations, not for each machine visited.
local function categories(field, group, label)
  local function valid(name)
    if data.raw[group] and data.raw[group][name] then return true end
    log(label .. " category " .. tostring(name) .. " does not exist.")
    return false
  end

  local function has(prototype, name)
    local list = prototype and prototype[field]
    if list then
      for _, current in pairs(list) do if current == name then return true end end
    end
    return false
  end

  local function append(prototype, name)
    local list = private_list(prototype[field])
    list[#list + 1] = name
    prototype[field] = list
  end

  local function add(prototype, name)
    if valid(name) and prototype and not has(prototype, name) then append(prototype, name) end
  end

  local function pair_exists(source, target)
    local known_source, known_target = valid(source), valid(target)
    return known_source and known_target
  end

  -- A target anywhere in the list rules out insertion, even before source.
  local function inherit(prototype, source, target)
    local list = prototype and prototype[field]
    if not list then return end
    local found = false
    for _, name in pairs(list) do
      if name == target then return end
      if name == source then found = true end
    end
    if found then append(prototype, target) end
  end

  local function if_add(prototype, source, target)
    if pair_exists(source, target) then inherit(prototype, source, target) end
  end

  local function type_if_add(kind, source, target)
    local prototypes = data.raw[kind]
    if not pair_exists(source, target) or not prototypes or source == target then return end
    for _, prototype in pairs(prototypes) do
      inherit(prototype, source, target)
    end
  end

  return has, add, if_add, type_if_add
end

machine.has_category, machine.add_category, machine.if_add_category, machine.type_if_add_category =
  categories("crafting_categories", "recipe-category", "Crafting")
machine.has_resource_category, machine.add_resource_category, machine.if_add_resource_category, machine.type_if_add_resource_category =
  categories("resource_categories", "resource-category", "Resource")

-- Bob's crafting machines have explicit effect lists. A donor may share its
-- list with other tiers. Leave missing defaults and closed machines alone.
function machine.allow_quality(prototype)
  local effects = prototype and prototype.allowed_effects
  if not effects then return end
  if type(effects) == "string" then
    if effects ~= "quality" then prototype.allowed_effects = {effects, "quality"} end
    return
  end
  if not effects[1] then return end
  for _, effect in ipairs(effects) do if effect == "quality" then return end end
  local list = private_list(effects)
  list[#list + 1] = "quality"
  prototype.allowed_effects = list
end

-- A whole tier can inherit dozens of categories. Append the missing suffix
-- to a single private array instead of scanning and recopying it per entry.
function machine.add_categories(prototype, additions)
  if not (prototype and additions) then return end
  local categories, seen, changed = prototype.crafting_categories, {}, nil
  for _, name in pairs(categories or {}) do seen[name] = true end
  for _, name in ipairs(additions) do
    if not seen[name] and data.raw["recipe-category"][name] then
      changed = changed or private_list(categories)
      changed[#changed + 1], seen[name] = name, true
    end
  end
  if changed then prototype.crafting_categories = changed end
end

function machine.copy_categories_from(kind, from_name, to_name, target_kind)
  local source, target = data.raw[kind], data.raw[target_kind or kind]
  if not (source and target) then return end
  local from, to = source[from_name], target[to_name]
  if from and from ~= to then machine.add_categories(to, from.crafting_categories) end
end

function machine.set_electric_load(prototype, usage, drain)
  local source = prototype and prototype.energy_source
  if not source or source.type ~= "electric" then return false end
  local own = private_list(source)
  own.drain = drain
  prototype.energy_source, prototype.energy_usage = own, usage
  return true
end
