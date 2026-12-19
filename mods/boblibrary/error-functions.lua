bobmods.lib.error = bobmods.lib.error or {}
local report = bobmods.lib.error

-- These functions explain a failed operation. A malformed argument must not
-- raise a second error and obscure the caller's original diagnostic.
local function has_name(value, label)
  if type(value) == "string" then return true end
  if value == nil then
    log(label .. " variable not passed")
  elseif type(value) == "table" then
    log(label .. " variable is a table.")
  else
    log(label .. " variable not a string.")
  end
  return false
end

local function prototype_error(kind, default_label)
  return function(value, name, desc)
    local label = tostring(name or default_label)
    if has_name(value, label) and not (data.raw[kind] and data.raw[kind][value]) then
      log(tostring(desc or label) .. " " .. value .. " does not exist.")
    end
  end
end

report.technology = prototype_error("technology", "Technology")
report.recipe = prototype_error("recipe", "Recipe")
report.resource = prototype_error("resource", "Resource")

function report.item(item, name)
  local label = tostring(name or "Item")
  if has_name(item, label) and not bobmods.lib.item.get_type(item) then
    log(label .. " " .. item .. " not a valid item of any type.")
  end
end

function report.item_of_type(item, expected, name)
  local label = tostring(name or "Item")
  if not has_name(item, label) then return end
  local actual = bobmods.lib.item.get_type(item)
  if not actual then
    log(label .. " " .. item .. " does not exist.")
  elseif actual ~= expected then
    log(label .. " " .. item .. " is of type: " .. actual .. ", expected: " .. tostring(expected))
  end
end

local function number_field(entry, key, label)
  if type(entry[key]) ~= "number" then log(label .. "." .. key .. " variable not a number.") end
end

local function check_entry(entry, label, kind)
  if type(entry) ~= "table" then
    log(label .. (entry == nil and " variable not passed" or " variable not a table"))
    return false
  end
  local valid_type = entry.type == "item" or entry.type == "fluid"
  if type(entry.name) ~= "string" then
    log(label .. ".name variable not a string.")
  elseif valid_type and not bobmods.lib.item.exists(entry.type, entry.name) then
    log(label .. " " .. entry.name .. " does not exist as " .. entry.type .. ".")
  end
  if not valid_type then log(label .. ".type not a valid " .. kind .. " item type") end
  return true
end

function report.ingredient(ingredient, name)
  local label = tostring(name or "Ingredient")
  if check_entry(ingredient, label, "ingredient") then number_field(ingredient, "amount", label) end
end

function report.result(result, name)
  local label = tostring(name or "Result")
  if not check_entry(result, label, "result") then return end
  if result.amount ~= nil then
    number_field(result, "amount", label)
  else
    number_field(result, "amount_min", label)
    number_field(result, "amount_max", label)
  end
  if result.independent_probability ~= nil then number_field(result, "independent_probability", label) end
end
