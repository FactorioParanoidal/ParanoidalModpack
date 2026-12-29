-- Keep the public data-util entry point for all three phases and compat mods.
local M = {mod_name = "aai-industry", mod_path = "__aai-industry__", str_gsub = string.gsub}
for name, fn in pairs(require("prototypes.recipe-edits")) do M[name] = fn end
for name, fn in pairs(require("prototypes.research-edits")) do M[name] = fn end

require("__aai-industry__.shared")(M)

function M.remove_from_table(list, item)
  for i, value in ipairs(list) do
    if value == item then table.remove(list, i); return end
  end
end
function M.table_contains(list, check)
  for _, value in pairs(list) do if value == check then return true end end
  return false
end
function M.conditional_modify(spec)
  local bucket = data.raw[spec.type]
  local prototype = bucket and bucket[spec.name]
  if not prototype then return end
  for key, value in pairs(spec) do
    if key ~= "name" and key ~= "type" then
      prototype[key] = type(value) == "table" and table.deepcopy(value) or value
    end
  end
  return prototype
end

-- Return a detached list only when the burner is eligible and needs a change.
local default_fuel = {"chemical"}
function M.expanded_fuel_categories(list, category, required)
  list = list or default_fuel
  local eligible = not required
  for _, value in pairs(list) do
    if value == category then return end
    if value == required then eligible = true end
  end
  if not eligible then return end
  local copy = table.deepcopy(list)
  copy[#copy + 1] = category
  return copy
end

function M.add_fuel_category(burner, category)
  local expanded = M.expanded_fuel_categories(burner.fuel_categories, category)
  if expanded then burner.fuel_categories = expanded end
end

function M.technology_icon_xx(xx, path, size)
  local scale = size / 512
  return {
    {icon = path, icon_size = size},
    {icon = "__core__/graphics/icons/technology/constants/" .. xx .. ".png", icon_size = 128,
      scale = scale, shift = {100 * scale, 100 * scale}, floating = true},
  }
end
function M.technology_icon_constant_capacity(path, size)
  return M.technology_icon_xx("constant-capacity", path, size)
end
function M.sub_icons(icon_main, ...)
  local result = {{icon = icon_main, shift = {2, 0}, icon_size = 64}}
  for _, value in ipairs({...}) do
    local icon = type(value) == "table" and table.deepcopy(value) or {icon = value}
    icon.scale, icon.shift, icon.icon_size = icon.scale or 0.25, icon.shift or {-7, -7}, icon.icon_size or 64
    result[#result + 1] = icon
  end
  return result
end
return M
