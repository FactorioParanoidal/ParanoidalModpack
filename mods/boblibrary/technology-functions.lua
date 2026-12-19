bobmods.lib.tech = bobmods.lib.tech or {}
local tech = bobmods.lib.tech

local function technology(name)
  local prototype = type(name) == "string" and data.raw.technology[name]
  if prototype then return prototype end
  log(debug.traceback())
  bobmods.lib.error.technology(name)
end

local function packs(name)
  local prototype = technology(name)
  return prototype and prototype.unit and prototype.unit.ingredients
end

-- Science packs in 2.1 can belong to any item subtype, regardless of whether
-- a fluid of the same name exists. Removed inputs need no live prototype.
local function valid_pack(name)
  if type(name) == "string" and bobmods.lib.item.exists("item", name) then return true end
  log("Unknown science pack: " .. tostring(name))
  return false
end

local function put_pack(list, pack, amount, only_new)
  for _, row in ipairs(list) do
    if row[1] == pack then
      if not only_new then row[2] = row[2] + amount end
      return
    end
  end
  list[#list + 1] = { pack, amount }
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
  local list = packs(name)
  if not list or type(old) ~= "string" or old == new or not valid_pack(new) then return end
  local amount = take_pack(list, old)
  if amount > 0 then put_pack(list, new, amount) end
end

local function add_pack(name, pack, amount, only_new)
  local list = packs(name)
  if list and type(amount) == "number" and amount > 0 and valid_pack(pack) then
    put_pack(list, pack, amount, only_new)
  end
end

function tech.add_new_science_pack(name, pack, amount) add_pack(name, pack, amount, true) end
function tech.add_science_pack(name, pack, amount) add_pack(name, pack, amount, false) end

local function add_packs(list, inputs, replace)
  for _, row in ipairs(inputs) do
    if type(row) == "table" and type(row[2]) == "number" and row[2] > 0 and valid_pack(row[1]) then
      put_pack(list, row[1], row[2])
    elseif replace then
      return false
    end
  end
  return true
end

function tech.add_science_packs(name, inputs)
  local list = packs(name)
  if list and type(inputs) == "table" then add_packs(list, inputs, false) end
end

function tech.remove_science_pack(name, pack)
  local list = packs(name)
  if list and type(pack) == "string" then take_pack(list, pack) end
end

function tech.clear_science_packs(name)
  local prototype = technology(name)
  if prototype and prototype.unit then prototype.unit.ingredients = {} end
end

function tech.set_science_packs(name, inputs)
  local prototype = technology(name)
  if not (prototype and prototype.unit and type(inputs) == "table") then return end
  local list = {}
  if add_packs(list, inputs, true) then prototype.unit.ingredients = list end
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
  unit.count = count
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
  local effects = prototype.effects or {}
  effects[#effects + 1] = { type = "unlock-recipe", recipe = recipe }
  prototype.effects = effects
end

function tech.remove_recipe_unlock(name, recipe)
  local prototype = technology(name)
  local effects = prototype and prototype.effects
  if not effects or type(recipe) ~= "string" then return end
  for i = #effects, 1, -1 do
    local effect = effects[i]
    if effect.type == "unlock-recipe" and effect.recipe == recipe then table.remove(effects, i) end
  end
end

local function remove_prerequisite(prototype, required)
  local list = prototype.prerequisites
  if not list then return false end
  local removed = false
  for i = #list, 1, -1 do
    if list[i] == required then
      table.remove(list, i)
      removed = true
    end
  end
  return removed
end

local function add_prerequisite(prototype, required)
  if prototype.name == required then return end
  local list = prototype.prerequisites or {}
  for _, name in ipairs(list) do if name == required then return end end
  list[#list + 1] = required
  prototype.prerequisites = list
end

local function replace_prerequisite(prototype, old, new)
  if old == new or prototype.name == new then return end
  if remove_prerequisite(prototype, old) then add_prerequisite(prototype, new) end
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
