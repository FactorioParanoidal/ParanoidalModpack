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

local fixed, private = fuel.fixed_amount, require("__boblibrary__/private-list")
local function scaled(entry, old, value)
  local copy = private(entry)
  if entry.ignored_by_stats then copy.ignored_by_stats = entry.ignored_by_stats * value / old end
  if entry.ignored_by_productivity then copy.ignored_by_productivity = entry.ignored_by_productivity * value / old end
  if entry.type ~= "fluid" and (value > 65535 or (copy.ignored_by_stats or 0) > 65535
      or (copy.ignored_by_productivity or 0) > 65535) then return end
  copy.type, copy.name, copy.amount = entry.type or "item", entry.name or entry[1], value
  copy[1], copy[2] = nil, nil
  return copy
end

-- A package is shared by all of its filling and emptying routes. If one
-- half has a non-fixed yield or cannot be scaled, keep the entire family at
-- its original capacity. Otherwise emptying it could multiply the liquid.
local families, pending = {}, {}
local function prepare(recipe, fill, empty, liquid, full)
  if capacity <= 0 then
    if fill then fuel.initialize_fill(data.raw, liquid, full) end
    return
  end
  local name, container, substance = full.name or full[1], empty.name or empty[1], liquid.name or liquid[1]
  local family = families[name] or {container = container, substance = substance}
  families[name] = family
  local units, volume = fixed(full), fixed(liquid)
  if family.invalid or family.container ~= container or family.substance ~= substance
      or not units or not volume or fixed(empty) ~= units
      or (family.volume and family.volume * units ~= volume * family.units) then
    family.invalid = true
    return
  end
  -- A lone fill or a deliberately lossy return is not a capacity template.
  -- Compare the original volume per package, not the number made per craft.
  family.volume, family.units = volume, units
  family[fill and "fills" or "empties"] = true
  local count = units * multiple
  local tank, fluid, package = scaled(empty, units, count), scaled(liquid, volume, capacity * count), scaled(full, units, count)
  if not (tank and fluid and package) then family.invalid = true; return end
  local contents = fill and recipe.ingredients or recipe.results
  local pair = contents[1] == empty and {tank, fluid} or {fluid, tank}
  pending[#pending + 1] = {recipe = recipe, family = family, fill = fill, pair = pair, fluid = fluid, full = package}
end

if conversions then
  for _, row in ipairs(conversions) do prepare(row[1], row[2], row[3], row[4], row[5]) end
else
  -- Standalone: preserve the recipe batch and still initialize filled fuel.
  local shape = require("tweaks.custom.barrel-shape")
  local empty_items = C and C.empty_barrels or {barrel = true, ["bob-gas-canister"] = true, ["bob-empty-canister"] = true}
  for _, recipe in pairs(data.raw.recipe) do
    local fill, empty, liquid, full = shape(recipe, empty_items)
    if fill ~= nil then prepare(recipe, fill, empty, liquid, full) end
  end
end

for _, row in ipairs(pending) do
  if not row.family.invalid and row.family.fills and row.family.empties then
    local recipe = row.recipe
    if row.fill then
      recipe.ingredients, recipe.results = row.pair, {row.full}
      fuel.initialize_fill(data.raw, row.fluid, row.full)
    else
      recipe.ingredients, recipe.results = {row.full}, row.pair
    end
    recipe.energy_required = duration
  end
end
