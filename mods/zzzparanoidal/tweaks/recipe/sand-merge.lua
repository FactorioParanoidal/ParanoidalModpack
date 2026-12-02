-- Единый песок: aai-industry вводит предмет "sand", Angels — "angels-solid-sand".
-- Два «Песка» дублировались в поиске; aai-шный не производился (рецепт скрыт),
-- но оставался в bob-glass и триггере glass-processing. Переводим все ссылки
-- на angels-solid-sand и удаляем aai-шные предмет и рецепт.
local OLD, NEW = "sand", "angels-solid-sand"
if not (data.raw.item[OLD] and data.raw.item[NEW]) then return end

local additive = {amount = true, ignored_by_stats = true, ignored_by_productivity = true}
local non_fixed = {amount_min = true, amount_max = true, probability = true, independent_probability = true,
  shared_probability = true, extra_count_fraction = true}
local function item_named(entry, name)
  return (entry.type == nil or entry.type == "item") and (entry.name or entry[1]) == name
end
local function sum_fields(a, b)
  local amount_a, amount_b = a.amount or a[2], b.amount or b[2]
  if not (amount_a and amount_b and a.name and b.name) then return end
  for key in pairs(non_fixed) do
    if a[key] ~= nil or b[key] ~= nil then return end
  end
  for key, value in pairs(a) do
    if key ~= "name" and key ~= "type" and not additive[key] and b[key] ~= value then return end
  end
  for key, value in pairs(b) do
    if key ~= "name" and key ~= "type" and not additive[key] and a[key] ~= value then return end
  end
  local summed = {}
  for key in pairs(additive) do
    if a[key] ~= nil or b[key] ~= nil then
      local value = (a[key] or 0) + (b[key] or 0)
      if value > 65535 then return end
      summed[key] = value
    end
  end
  return summed
end

-- A recipe may have distinct rolls for one product, but cannot take the same
-- typed ingredient twice. Preserve the two sand identities if their ingredient
-- requirements cannot be represented together without changing who may craft.
for name, recipe in pairs(data.raw.recipe) do
  if name ~= OLD then
    local old, new
    for _, entry in ipairs(recipe.ingredients or {}) do
      if item_named(entry, OLD) then old = entry end
      if item_named(entry, NEW) then new = entry end
    end
    if old and new and not sum_fields(new, old) then
      log("zzzparanoidal: retaining distinct sand ingredients for " .. name)
      return
    end
  end
end

local function merge(list)
  if not list then return end
  local targets = {}
  for _, entry in ipairs(list) do
    if item_named(entry, NEW) then targets[#targets + 1] = entry end
  end
  for i = #list, 1, -1 do
    local entry = list[i]
    if item_named(entry, OLD) then
      local folded = false
      for _, target in ipairs(targets) do
        local fields = sum_fields(target, entry)
        if fields then
          for key, value in pairs(fields) do target[key] = value end
          table.remove(list, i)
          folded = true
          break
        end
      end
      if not folded then
        if entry.name then entry.name = NEW else entry[1] = NEW end
      end
    end
  end
end

for name, recipe in pairs(data.raw.recipe) do
  if name ~= OLD then
    merge(recipe.ingredients)
    merge(recipe.results)
    if recipe.main_product == OLD then recipe.main_product = NEW end
  end
end

for _, tech in pairs(data.raw.technology) do
  if tech.effects then
    for i = #tech.effects, 1, -1 do
      local e = tech.effects[i]
      if e.type == "unlock-recipe" and e.recipe == OLD then table.remove(tech.effects, i) end
    end
  end
  local trigger = tech.research_trigger
  if trigger and trigger.item == OLD then trigger.item = NEW end
  if trigger and type(trigger.item) == "table" and trigger.item.name == OLD then trigger.item.name = NEW end
end

data.raw.recipe[OLD] = nil
data.raw.item[OLD] = nil
