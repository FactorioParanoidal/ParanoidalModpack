-- Capacity and early fuel initialization only. ReStack owns the stack sizes.
local C = mods["paranoidal-stack-sizes"] and require("__paranoidal-stack-sizes__/config")
local conversions = C and require("__paranoidal-stack-sizes__/selection").take_conversions()
local capacity = C and C.categories["barrel-fill"] or 0
if C and capacity <= 0 then return end
local fuel = require("tweaks.custom.energy-port-containers")
local duration, multiple = 2, 10
if capacity > 0 then
  if capacity <= 500 then multiple = math.ceil(500 / capacity)
  else duration = math.floor(capacity / 250) end
end

local function amount(entry) return entry.amount or entry[2] or 1 end
local function scale(entry, value)
  local old = amount(entry)
  if old > 0 then
    if entry.ignored_by_stats then entry.ignored_by_stats = entry.ignored_by_stats * value / old end
    if entry.ignored_by_productivity then entry.ignored_by_productivity = entry.ignored_by_productivity * value / old end
  end
  if entry.name then entry.amount = value else entry[2] = value end
end

local function apply(recipe, fill, empty, liquid, full)
  if capacity > 0 then
    -- Capacity is per filled container, including recipes with a multi-item batch.
    local count = amount(full) * multiple
    recipe.energy_required = duration
    scale(empty, amount(empty) * multiple)
    scale(liquid, capacity * count)
    scale(full, count)
  end
  if fill then fuel.initialize_fill(data.raw, liquid, full) end
end

if conversions then
  for _, row in ipairs(conversions) do apply(row[1], row[2], row[3], row[4], row[5]) end
else
  -- Standalone: preserve the recipe batch and still initialize filled fuel.
  local shape = require("tweaks.custom.barrel-shape")
  local empty_items = C and C.empty_barrels or {barrel = true, ["bob-gas-canister"] = true, ["bob-empty-canister"] = true}
  for _, recipe in pairs(data.raw.recipe) do
    local fill, empty, liquid, full = shape(recipe, empty_items)
    if fill ~= nil then apply(recipe, fill, empty, liquid, full) end
  end
end
