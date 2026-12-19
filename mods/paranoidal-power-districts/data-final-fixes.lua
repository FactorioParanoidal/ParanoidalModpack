-- Optional build dependencies. Limit the fallback to this mod's own recipes
-- and technologies; another mod's ppd-* prefix is not an ownership record.
local S = require("shared")
local function has_item(name)
  if data.raw.item[name] then return true end
  for kind in pairs(defines.prototypes.item) do
    if data.raw[kind] and data.raw[kind][name] then return true end
  end
  return false
end

local function retain(list, owner, description, exists)
  if not list then return nil end
  local keep = {}
  for _, value in ipairs(list) do
    local name = type(value) == "table" and (value.name or value[1]) or value
    if exists(name, value) then
      keep[#keep + 1] = value
    else
      log("ppd: " .. description .. " " .. tostring(name) .. " missing for " .. owner)
    end
  end
  return keep
end

local function technology(name)
  local tech = data.raw.technology[name]
  if not tech then return end
  tech.prerequisites = retain(tech.prerequisites, name, "prerequisite", function(p) return data.raw.technology[p] end)
  if tech.unit then tech.unit.ingredients = retain(tech.unit.ingredients, name, "science pack", has_item) end
end
local levels = {efficiency = S.EFFICIENCY_LEVELS, regulation = S.REGULATION_LEVELS, taps = S.TAP_LEVELS}
for key, name in pairs(S.TECH) do
  if levels[key] then
    for level = 1, levels[key] do technology(name .. level) end
  else
    technology(name)
  end
end

local function ingredient_exists(name, ingredient)
  if ingredient.type == "fluid" then return data.raw.fluid[name] end
  return has_item(name)
end
for _, tier in ipairs(S.TIERS) do
  local recipe = data.raw.recipe[tier.name]
  if recipe then recipe.ingredients = retain(recipe.ingredients, tier.name, "ingredient", ingredient_exists) end
end

-- The illustration is authored for four Bio accumulators, not four arbitrary batteries.
local tip = data.raw["tips-and-tricks-item"]["ppd-smoothing"]
if tip and not ((data.raw.accumulator or {})["bi-bio-accumulator"] and has_item("bi-bio-accumulator")) then
  tip.simulation = nil
  tip.localised_description = {"ppd-tips-sim.smooth-no-bio"}
end
