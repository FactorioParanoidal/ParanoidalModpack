local data_util = require("data-util")
if not mods["zzzparanoidal"] then require("__aai-industry__/gfx-c1") end

require("prototypes/phase-3/recipe/recipe")

-- if another mod has changed labs but not burner lab
data.raw.lab["burner-lab"].inputs = data.raw.lab["lab"].inputs

if data.raw.item["electronics-machine-1"] and data.raw.recipe["electronic-circuit-wood"] then
  data.raw.recipe["electronic-circuit-wood"].categories = {"electronics"} -- Factorio 2.1: category -> categories
end

--log( serpent.block( data.raw.wall, {comment = false, numformat = '%1.8g' } ) )
--log( serpent.block( data.raw, {comment = false, numformat = '%1.8g' } ) )

local max_level = nil
for i = 2, 5 do
  local tech = data.raw.technology["toolbelt-" .. i]
  if tech and tech.max_level then
    max_level = tech.max_level
    tech.max_level = nil
  end
end
if max_level and (type(max_level) ~= "number" or max_level > 6) then
  data.raw.technology["toolbelt-6"].max_level = max_level
end

local enable_tech_list = {"basic-logistics", "radar", "electricity", "basic-fluid-handling", "steam-power", "electric-lab", "electric-mining-drill"}
for _, tech_name in pairs(enable_tech_list) do
  if data.raw.technology[tech_name] then
    data.raw.technology[tech_name].enabled = true
  end
end

if data.raw["fuel-category"]["processed-chemical"] then
  -- add fuel category to burner types
  local burner_slots = {"burner", "energy_source"}
  for _, type in pairs({"assembling-machine", "beacon", "boiler", "burner-generator", "car", "spider-vehicle", "furnace", "inserter", "lab", "locomotive", "mining-drill", "reactor", "generator-equipment"}) do
    for _, proto in pairs(data.raw[type] or {}) do
      if proto.name ~= "fuel-processor" then
        for _, burner_slot in pairs(burner_slots) do
          local burner = proto[burner_slot]
          if burner and burner.type == "burner" then
            burner.fuel_categories = burner.fuel_categories or {"chemical"}
            if data_util.table_contains(burner.fuel_categories, "chemical")
              and not data_util.table_contains(burner.fuel_categories, "processed-chemical") then
              table.insert(burner.fuel_categories, "processed-chemical")
            end
          end
        end
      end
    end
  end
else -- scrub all techs from having it as a prereq
  for _, tech in pairs (data.raw.technology) do
    data_util.tech_remove_prerequisites (tech.name, {"fuel-processing"})
  end
end

for _, recipe in pairs(data.raw.recipe) do
  -- Factorio 2.1: main category = categories[1] (default {"crafting"}); the other categories are kept
  local categories = recipe.categories
  if (not categories or categories[1] == "crafting") and string.find(recipe.name, "science-pack", 1, true) and (not recipe.allow_hand_crafting) then
    recipe.categories = categories and table.deepcopy(categories) or {}
    recipe.categories[1] = "basic-crafting"
  end
end

for _, inserter in pairs(data.raw.inserter) do
  if inserter.energy_source and inserter.energy_source.type == "burner" then
    inserter.allow_burner_leech = true
  end
end

require("prototypes/phase-3/compatibility/krastorio2")
require("prototypes/phase-3/compatibility/dectorio/dectorio")
require("prototypes/phase-3/compatibility/base")
