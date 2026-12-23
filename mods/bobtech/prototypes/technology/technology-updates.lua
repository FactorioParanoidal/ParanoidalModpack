local tech, raw = bobmods.lib.tech, data.raw
local red, green = "automation-science-pack", "logistic-science-pack"
local production, utility = "production-science-pack", "utility-science-pack"
local function remove_from(names, parent)
  for _, name in ipairs(names) do
    if raw.technology[name] then tech.remove_prerequisite(name, parent) end
  end
end

local function craft(name, item, count)
  local technology = raw.technology[name]
  if not technology or not bobmods.lib.item.exists("item", item) then return end
  technology.unit = nil
  technology.research_trigger = {type = "craft-item", item = item, count = count}
  return technology
end

local function burner_phase()
  tech.add_recipe_unlock("bob-lab", "lab")
  tech.add_prerequisite(green, "bob-lab")
  tech.add_prerequisite("electronics", "bob-electricity")
  for _, recipe in ipairs({"copper-cable", "lab", "small-electric-pole"}) do
    tech.remove_recipe_unlock("electronics", recipe)
  end
  if mods["bobelectronics"] then
    craft("electronics", "copper-cable", 40)
    remove_from({"automation-2", "bob-water-miner-2", "bob-electrolyser-2", "bob-chemical-plant"}, "electronics")
    if mods["bobpower"] then remove_from({"bob-fluid-generator-1"}, "electronics") end
  else
    local electronics = raw.technology.electronics
    electronics.research_trigger = nil
    electronics.unit = {count = 20, time = 10, ingredients = {{red, 1}}}
    tech.add_prerequisite("automation", "electronics")
    tech.remove_prerequisite(red, "electronics")
    remove_from({"electric-mining-drill", "lamp", "repair-pack"}, red)
    tech.add_prerequisite("electronics", red)
    for _, name in ipairs({"electric-mining-drill", "fast-inserter", "lamp", "logistics", "radar", "repair-pack"}) do
      tech.add_prerequisite(name, "electronics")
    end
  end
  craft(red, "bob-burner-lab")
  if mods["bobgreenhouse"] then tech.add_prerequisite("bob-greenhouse", "bob-electricity") end
  if mods["bobplates"] then
    raw.recipe["bob-burner-lab"].enabled = false
    tech.add_prerequisite(red, "bob-burner-lab")
    remove_from({"bob-gas-canisters", "bob-fluid-barrel-processing"}, green)
  end
  if mods["bobmining"] and settings.startup["bobmods-mining-waterminers"].value and raw["resource-category"].water then
    tech.add_prerequisite("bob-water-miner-1", "electronics")
    remove_from({"bob-water-miner-2"}, green)
  end
  if mods["bobplates"] then
    for _, name in ipairs({"bob-electrolysis-1", "bob-air-compressor-1", "bob-water-bore-1"}) do
      tech.add_prerequisite(name, "electronics")
    end
  end
  tech.add_science_pack("steel-processing", green, 1)
  tech.add_prerequisite("steel-processing", green)
  if raw.technology["bob-alloy-processing"] then tech.add_prerequisite("steel-processing", "bob-alloy-processing") end
  remove_from({"advanced-material-processing", "automation-2", "electric-energy-distribution-1", "engine", "military-2",
    "solar-energy", "bob-chemical-plant", "bob-drills-2", "bob-area-drills-2"}, green)
  tech.add_science_pack("heavy-armor", green, 1)
  if mods["bobassembly"] then
    remove_from({"bob-electrolyser-2", "bob-distillery-2"}, green)
    remove_from({"bob-distillery-2"}, "bob-alloy-processing")
  end
  if mods["boblogistics"] then remove_from({"bob-repair-pack-2"}, green) end
  local steam = raw.technology["steam-power"]
  if steam and raw.technology["bob-steam-engine-1"] then
    tech.remove_recipe_unlock("steam-power", "steam-engine")
    steam.localised_description = {"technology-description.bob-steam-power-alt"}
  end
  if mods["bobpower"] then
    bobmods.lib.recipe.enabled("bob-burner-generator", false)
    local engine = raw.technology["bob-steam-engine-1"]
    if engine then
      engine.icon = "__bobpower__/graphics/icons/technology/steam-engine.png"
      if raw.technology["bob-steam-engine-2"] then tech.add_prerequisite("bob-steam-engine-2", engine.name) end
    end
    remove_from({"bob-steam-engine-2", "bob-boiler-2", "bob-fluid-generator-1", "bob-heat-pipe-1"}, green)
  end
  local wall = craft("stone-wall", "stone-brick", 25)
  if wall then wall.prerequisites = {} end
end

return function(routes)
  tech.remove_science_pack("logistics-3", production)
  tech.replace_prerequisite("logistics-3", production, "chemical-science-pack")
  tech.add_prerequisite("logistics-3", "logistics-2")
  require("prototypes.technology.logistic-science")
  if raw.item["bob-bronze-alloy"] then tech.add_prerequisite("chemical-science-pack", "bob-alloy-processing") end
  -- A failed batch substitution must not remove gates for the old inputs.
  if routes.production then
    tech.replace_prerequisite(production, "productivity-module", routes.production.assembler)
    tech.remove_prerequisite(production, "railway")
    if routes.production.plant then tech.add_prerequisite(production, routes.production.plant) end
  end
  if routes.utility then
    tech.replace_prerequisite(utility, "robotics", "electric-engine")
    for _, gate in ipairs(routes.utility) do tech.add_prerequisite(utility, gate) end
  end
  local setting = settings.startup["bobmods-logistics-inserteroverhaul"]
  local overhaul = setting and setting.value
  tech.add_prerequisite("bob-advanced-research", overhaul and "bob-bulk-inserter-2" or "bulk-inserter")
  tech.add_prerequisite("bob-advanced-logistic-science-pack", overhaul and "bob-express-inserter" or "fast-inserter")
  if settings.startup["bobmods-burnerphase"].value then burner_phase() end
end
