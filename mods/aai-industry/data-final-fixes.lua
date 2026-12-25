local util = require("data-util")
if not mods["zzzparanoidal"] then require("__aai-industry__/gfx-c1") end
require("prototypes/phase-3/recipe/recipe")

local raw = data.raw
local labs, technologies = raw.lab, raw.technology
-- Match the electric lab at this phase. Later pack restrictions may apply to
-- one machine only; sharing the input array would edit both prototypes.
if labs["burner-lab"] and labs.lab and labs.lab.inputs then
  labs["burner-lab"].inputs = table.deepcopy(labs.lab.inputs)
end

local set_primary = util.set_primary_category
local wood = raw.recipe["electronic-circuit-wood"]
if wood and not wood.hidden and raw["recipe-category"].electronics then
  local bob = raw["assembling-machine"]["bob-electronics-machine-1"]
  if bob and util.table_contains(bob.crafting_categories or {}, "electronics") then
    -- Keep the original route (including implicit hand crafting). Bob may
    -- already have supplied the extra category during data-updates.
    local categories = wood.categories or {"crafting"}
    if not util.table_contains(categories, "electronics") then
      local copy = table.deepcopy(categories)
      copy[#copy + 1] = "electronics"
      wood.categories = copy
    end
  elseif raw.item["electronics-machine-1"] then
    set_primary(wood, "electronics")
  end
end

-- A multi-level bonus must end on the final declared tier. Do not lose an
-- earlier infinite/longer cap to an unrelated shorter tier later in the list.
local last = technologies["toolbelt-6"]
if last then
  local cap = last.max_level
  for i = 2, 5 do
    local tech = technologies["toolbelt-" .. i]
    if tech and tech.max_level then
      local level = tech.max_level
      if level == "infinite" or (cap ~= "infinite" and level > (cap or 6)) then cap = level end
      tech.max_level = nil
    end
  end
  last.max_level = cap
end

for _, name in ipairs({"basic-logistics", "radar", "electricity", "basic-fluid-handling", "steam-power",
    "electric-lab", "electric-mining-drill"}) do
  local tech = technologies[name]
  if tech and not tech.hidden then tech.enabled = true end
end

local function processed_fuel(prototype, field)
  local burner = prototype[field]
  if not burner or burner.type ~= "burner" then return end
  local list = burner.fuel_categories
  if list and (not util.table_contains(list, "chemical") or util.table_contains(list, "processed-chemical")) then return end
  -- Only replace the changed list. Other burner fields (including connectors
  -- and smoke) are borrowed unchanged; never mutate the original source.
  local copy = {}
  for key, value in pairs(burner) do copy[key] = value end
  util.add_fuel_category(copy, "processed-chemical")
  prototype[field] = copy
end
if raw["fuel-category"]["processed-chemical"] then
  for _, kind in ipairs({"assembling-machine", "beacon", "boiler", "burner-generator", "car", "spider-vehicle",
      "furnace", "inserter", "lab", "locomotive", "mining-drill", "reactor", "generator-equipment"}) do
    for name, proto in pairs(raw[kind] or {}) do
      if name ~= "fuel-processor" then
        processed_fuel(proto, "burner")
        processed_fuel(proto, "energy_source")
      end
    end
  end
end
-- The category remains available for existing fuel and external burners even
-- when the AAI processor is disabled. It does not imply a usable research gate.
local processing = technologies["fuel-processing"]
if not processing or (not settings.startup["aai-fuel-processor"].value and processing.hidden) then
  util.remove_prerequisites_from_all("fuel-processing")
end

for name, recipe in pairs(raw.recipe) do
  if not recipe.allow_hand_crafting and (not recipe.categories or recipe.categories[1] == "crafting")
      and name:find("science-pack", 1, true) then
    set_primary(recipe, "basic-crafting")
  end
end
for _, inserter in pairs(raw.inserter) do
  if inserter.energy_source and inserter.energy_source.type == "burner" then inserter.allow_burner_leech = true end
end
require("prototypes/phase-3/compatibility/krastorio2")
require("prototypes/phase-3/compatibility/dectorio/dectorio")
require("prototypes/phase-3/compatibility/base")
