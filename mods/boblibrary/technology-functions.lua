bobmods.lib.tech = bobmods.lib.tech or {}
local tech = bobmods.lib.tech
local private_list = require("private-list")

local function technology(name)
  local prototype = type(name) == "string" and data.raw.technology[name]
  if prototype then return prototype end
  log(debug.traceback())
  bobmods.lib.error.technology(name)
end

local function own_unit(prototype)
  if not (prototype and prototype.unit) then return end
  prototype.unit = private_list(prototype.unit)
  return prototype.unit
end

-- Prepare edits off-prototype. A failed replacement must not take away the
-- old pack, even if the destination was already near the uint16 limit.
local function packs(name)
  local prototype = technology(name)
  local unit = prototype and prototype.unit
  if unit and unit.ingredients then return prototype, private_list(unit.ingredients) end
end

local function valid_amount(amount)
  return type(amount) == "number" and amount > 0 and amount <= 65535 and amount % 1 == 0
end

-- Science packs in 2.1 can belong to any item subtype, regardless of whether
-- a fluid of the same name exists. Removed inputs need no live prototype.
local function valid_pack(name)
  if type(name) == "string" and bobmods.lib.item.exists("item", name) then return true end
  log("Unknown science pack: " .. tostring(name))
  return false
end

local function put_pack(list, pack, amount, only_new)
  if not valid_amount(amount) then return false end
  for i, row in ipairs(list) do
    if row[1] == pack then
      if only_new then return true end
      local combined = row[2] + amount
      if not valid_amount(combined) then return false end
      list[i] = {pack, combined}
      return true
    end
  end
  list[#list + 1] = {pack, amount}
  return true
end

local function take_pack(list, pack)
  local total = 0
  for i = #list, 1, -1 do
    if list[i][1] == pack then
      total = total + list[i][2]
      table.remove(list, i)
    end
  end
  return total
end

function tech.replace_science_pack(name, old, new)
  local prototype, list = packs(name)
  if not list or type(old) ~= "string" or old == new or not valid_pack(new) then return false end
  local amount = take_pack(list, old)
  if not put_pack(list, new, amount) then return false end
  own_unit(prototype).ingredients = list
  return true
end

local function add_pack(name, pack, amount, only_new)
  local prototype, list = packs(name)
  if not list or not valid_pack(pack) or not put_pack(list, pack, amount, only_new) then return false end
  own_unit(prototype).ingredients = list
  return true
end

function tech.add_new_science_pack(name, pack, amount) return add_pack(name, pack, amount, true) end
function tech.add_science_pack(name, pack, amount) return add_pack(name, pack, amount, false) end

local function add_packs(list, inputs)
  if type(inputs) ~= "table" or not inputs[1] then return false end
  for _, row in ipairs(inputs) do
    if type(row) ~= "table" or not valid_pack(row[1]) or not put_pack(list, row[1], row[2]) then return false end
  end
  return true
end

function tech.add_science_packs(name, inputs)
  local prototype, list = packs(name)
  if not list or not add_packs(list, inputs) then return false end
  own_unit(prototype).ingredients = list
  return true
end

function tech.remove_science_pack(name, pack)
  local prototype, list = packs(name)
  if not list or type(pack) ~= "string" or take_pack(list, pack) == 0 then return false end
  own_unit(prototype).ingredients = list
  return true
end

function tech.clear_science_packs(name)
  local prototype = technology(name)
  local unit = own_unit(prototype)
  if unit then unit.ingredients = {} end
end

function tech.set_science_packs(name, inputs)
  local prototype = technology(name)
  if not (prototype and prototype.unit and type(inputs) == "table") then return end
  local list = {}
  if not add_packs(list, inputs) then return false end
  own_unit(prototype).ingredients = list
  return true
end

function tech.set_science_pack_count(name, count)
  local prototype = technology(name)
  local unit = prototype and prototype.unit
  if not unit then return end -- trigger-only research
  if unit.count_formula ~= nil then
    log("Not replacing the research cost formula of " .. name .. " with a fixed count.")
    return
  end
  if type(count) ~= "number" or count <= 0 or count % 1 ~= 0 then
    log("Invalid science pack count for " .. name .. ": " .. tostring(count))
    return
  end
  own_unit(prototype).count = count
end

local function has_unlock(prototype, recipe)
  if not prototype.effects then return false end
  for _, effect in ipairs(prototype.effects) do
    if effect.type == "unlock-recipe" and effect.recipe == recipe then return true end
  end
  return false
end

local function valid_recipe(name)
  if type(name) == "string" and data.raw.recipe[name] then return true end
  log(debug.traceback())
  bobmods.lib.error.recipe(name)
  return false
end

function tech.has_recipe_unlock(name, recipe)
  local prototype = technology(name)
  return prototype ~= nil and valid_recipe(recipe) and has_unlock(prototype, recipe)
end

function tech.add_recipe_unlock(name, recipe)
  local prototype = technology(name)
  if not prototype or not valid_recipe(recipe) or has_unlock(prototype, recipe) then return end
  local effects = private_list(prototype.effects)
  effects[#effects + 1] = { type = "unlock-recipe", recipe = recipe }
  prototype.effects = effects
end

-- A producer can supply a large family at once. Keep the first occurrence,
-- including its metadata, and append only absent recipes in the caller's order.
-- In strict mode no member is published if the family is incomplete.
function tech.add_recipe_unlocks(name, recipes, strict)
  local target = data.raw.technology[name]
  if not target or type(recipes) ~= "table" then return false end
  local known, effects = {}
  if target.effects then
    for _, effect in ipairs(target.effects) do
      if effect.type == "unlock-recipe" and effect.recipe then known[effect.recipe] = true end
    end
  end
  for _, recipe in ipairs(recipes) do
    if type(recipe) ~= "string" or not data.raw.recipe[recipe] then
      if strict then return false end
    elseif not known[recipe] then
      known[recipe] = true
      effects = effects or private_list(target.effects)
      effects[#effects + 1] = {type = "unlock-recipe", recipe = recipe}
    end
  end
  if effects then target.effects = effects end
  return true
end

-- A missing unlock is common when processing several possible owners.
-- Only start a new list once we know the source actually loses an effect.
local function prefix(effects, first_removed)
  local kept = {}
  for i = 1, first_removed - 1 do kept[i] = effects[i] end
  return kept
end

function tech.remove_recipe_unlock(name, recipe)
  local prototype = technology(name)
  local effects = prototype and prototype.effects
  if not effects or type(recipe) ~= "string" then return end
  local kept
  for i, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" and effect.recipe == recipe then
      kept = kept or prefix(effects, i)
    elseif kept then
      kept[#kept + 1] = effect
    end
  end
  if kept then prototype.effects = kept end
end

-- Move existing unlocks only, preserving hidden flags, custom descriptions
-- and requested order. A barrel registry can contain hundreds of pairs.
function tech.transfer_recipe_unlocks(from, to, names)
  if from == to or not names[1] then return end
  local source, target = technology(from), technology(to)
  if not (source and target and source.effects) then return end
  local wanted, moves, kept = {}, {}
  for _, name in ipairs(names) do if data.raw.recipe[name] then wanted[name] = true end end
  for i, effect in ipairs(source.effects) do
    local name = effect.type == "unlock-recipe" and effect.recipe
    if name and wanted[name] then
      kept = kept or prefix(source.effects, i)
      moves[name] = moves[name] or effect
    elseif kept then
      kept[#kept + 1] = effect
    end
  end
  if not kept then return end
  local effects = private_list(target.effects)
  for _, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" and effect.recipe then moves[effect.recipe] = nil end
  end
  for _, name in ipairs(names) do
    if moves[name] then
      effects[#effects + 1] = table.deepcopy(moves[name])
      moves[name] = nil
    end
  end
  source.effects, target.effects = kept, effects
end

-- Unlike transfer_recipe_unlocks, a redirect also creates a missing unlock.
-- Do not strand an existing recipe when a compatibility provider is disabled.
function tech.redirect_recipe_unlocks(from, to, recipes)
  local target = data.raw.technology[to]
  if not target or target.hidden or target.enabled == false or not recipes[1] then return false end
  for _, recipe in ipairs(recipes) do if not data.raw.recipe[recipe] then return false end end
  if data.raw.technology[from] then tech.transfer_recipe_unlocks(from, to, recipes) end
  return tech.add_recipe_unlocks(to, recipes, true)
end

local function remove_prerequisite(prototype, required)
  local list = prototype.prerequisites
  if not list then return false end
  local removed = false
  for i = #list, 1, -1 do
    if list[i] == required then
      if not removed then
        list = private_list(list)
        prototype.prerequisites = list
        removed = true
      end
      table.remove(list, i)
    end
  end
  return removed
end

local function add_prerequisite(prototype, required, owned)
  if prototype.name == required then return end
  local list = prototype.prerequisites
  if not list then
    prototype.prerequisites = {required}
    return
  end
  for _, name in ipairs(list) do if name == required then return end end
  if not owned then list = private_list(list) end
  list[#list + 1] = required
  prototype.prerequisites = list
end

local function replace_prerequisite(prototype, old, new)
  if old == new or prototype.name == new then return end
  if remove_prerequisite(prototype, old) then add_prerequisite(prototype, new, true) end
end

function tech.replace_prerequisite(name, old, new)
  local prototype = technology(name)
  if prototype and type(old) == "string" and technology(new) then replace_prerequisite(prototype, old, new) end
end

function tech.global_replace_prerequisite(old, new)
  if type(old) ~= "string" or old == new or not technology(new) then return end
  for _, prototype in pairs(data.raw.technology) do replace_prerequisite(prototype, old, new) end
end

function tech.add_prerequisite(name, required)
  local prototype = technology(name)
  if prototype and technology(required) then add_prerequisite(prototype, required) end
end

function tech.remove_prerequisite(name, required)
  local prototype = technology(name)
  if prototype and type(required) == "string" then remove_prerequisite(prototype, required) end
end

function tech.hide(name)
  local prototype = technology(name)
  if prototype then prototype.hidden, prototype.enabled = true, false end
end

function tech.ignore_tech_cost_multiplier(name, ignore)
  local prototype = technology(name)
  if prototype and type(ignore) == "boolean" then prototype.ignore_tech_cost_multiplier = ignore end
end

function tech.technology_icon_constant(icon, constant, x, y)
  if type(icon) ~= "table" or not icon.icon or not icon.icon_size then
    log(debug.traceback())
    log("Expected a technology icon with icon and icon_size")
    return nil
  end
  return {
    table.deepcopy(icon),
    { icon = constant, icon_size = 128, scale = 0.5, shift = { (x or 100) * 0.5, (y or 100) * 0.5 }, floating = true },
  }
end

function tech.technology_line_icon_constant(line, first, last, icon, constant)
  for i = first, last do
    local prototype = technology(line .. "-" .. i)
    if prototype then
      local icons = tech.technology_icon_constant(icon, constant)
      if not icons then return end
      prototype.icons = icons
    end
  end
end
