-- Ordered ingredient edits shared by Assembly's data-updates families.
-- A number in the first column adds that amount; a string replaces that
-- ingredient, preserving its quantity. Column three is an optional owner gate.
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local K = {machines = raw["assembling-machine"]}
local limits = settings.startup["bobmods-assembly-limits"].value
function K.option(suffix)
  local option = settings.startup["bobmods-assembly-" .. suffix]
  return option and option.value
end
function K.link(kind, from, to)
  local prototypes = raw[kind]
  local source, target = prototypes and prototypes[from], prototypes and prototypes[to]
  if not (source and target) or source == target or target.hidden then return end
  if source.fast_replaceable_group ~= target.fast_replaceable_group then return end
  source.next_upgrade = to
end
function K.limit(name, count)
  local machine = limits and K.machines[name]
  if machine then machine.ingredient_count = count end
end
function K.contains(recipe, name)
  for _, row in ipairs(recipe.ingredients or {}) do
    if (row.type or "item") == "item" and (row.name or row[1]) == name then return true end
  end
  return false
end
function K.gate(owner, required)
  if owner and required and raw.technology[owner] and raw.technology[required] then tech.add_prerequisite(owner, required) end
end
function K.apply(name, owner, changes)
  local recipe = raw.recipe[name]
  if not recipe then return end
  owner = owner or name
  local last_gate
  for _, row in ipairs(changes) do
    local source, material, gate = row[1], row[2], row[3]
    if raw.item[material] and (not gate or raw.technology[gate]) then
      local used
      if type(source) == "number" then
        used = api.add_ingredient(name, {type = "item", name = material, amount = source})
      else
        used = api.replace_ingredient(name, source, material, "item")
      end
      -- Another provider may already have converted this exact input. An
      -- unrelated, absent source is not grounds for blocking the technology.
      -- Other edits in this batch only change the bill, not prerequisites.
      if gate and gate ~= last_gate and (used or K.contains(recipe, material)) then
        K.gate(owner, gate)
        last_gate = gate
      end
    end
  end
end
function K.bearing(name, gate)
  if raw.item[name] then return {5, name, gate} end
  return {3, "iron-gear-wheel"}
end
K.processor = {"processing-unit", "bob-advanced-processing-unit", "bob-advanced-processing-unit"}
function K.furnace(first, second, first_tech, second_tech)
  K.apply(first, first_tech, {
    {"steel-plate", "bob-invar-alloy", "bob-invar-processing"},
    {"stone-brick", "bob-titanium-plate", "bob-titanium-processing"},
  })
  K.apply(second, second_tech, {
    {"steel-plate", "bob-copper-tungsten-alloy", "bob-tungsten-processing"},
    {"stone-brick", "tungsten-plate", "bob-tungsten-processing"}, K.processor,
  })
end
return K
