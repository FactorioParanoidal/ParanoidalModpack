local M = {}

local function set_one(name, enabled)
  local tech = data.raw.technology[name]
  if tech then tech.enabled = enabled end
end

local function set_enabled(targets, enabled)
  if type(targets) ~= "table" then return set_one(targets, enabled) end
  for _, name in pairs(targets) do set_one(name, enabled) end
end
function M.disable_technology(targets) set_enabled(targets, false) end
function M.enable_technology(targets) set_enabled(targets, true) end

-- Only enqueue actual recipes. Keep Angel's OV as the sole writer of the
-- unlock queue; later stages may intentionally move or remove these effects.
function M.unlock(technology, recipe)
  if not (data.raw.technology[technology] and data.raw.recipe[recipe]) then return false end
  angelsmods.functions.OV.add_unlock(technology, recipe)
  return true
end

function M.mixing(metal, levels)
  for variant, level in ipairs(levels) do
    local suffix = metal == "steel" and variant == 1 and "" or "-" .. variant
    M.unlock("angels-" .. metal .. "-smelting-" .. level, "molten-" .. metal .. "-alloy-mixing" .. suffix)
  end
end

function M.integrated(metal, level)
  local base = "angels-" .. metal .. "-smelting-"
  -- Fall back only if the second technology does not exist. A hidden or
  -- disabled technology is not permission to move the process earlier.
  if level == 2 and not data.raw.technology[base .. level] then level = 1 end
  return M.unlock(base .. level, "molten-" .. metal .. "-remelting")
end
return M
