local data_util = require("data-util")

local merge_ingredients = data_util.merge_ingredients

local function replace_material_research()
  local technologies, target = data.raw.technology, "kr-stone-processing"
  local owner = technologies[target]
  if not owner or owner.hidden or owner.enabled == false then return end
  -- AAI's stone research may also carry unlocks added by other integrations.
  -- Retiring the prototypes must not strand those recipes.
  local effects, known = table.deepcopy(owner.effects or {}), {}
  for _, effect in ipairs(effects) do
    if effect.type == "unlock-recipe" then known[effect.recipe] = true end
  end
  for _, name in ipairs({"sand-processing", "glass-processing"}) do
    local source = technologies[name]
    for _, effect in ipairs(source and source.effects or {}) do
      if effect.type ~= "unlock-recipe" then return end
      if not known[effect.recipe] and data.raw.recipe[effect.recipe] then
        effects[#effects + 1], known[effect.recipe] = table.deepcopy(effect), true
      end
    end
  end
  owner.effects = effects
  for name, proto in pairs(technologies) do
    local list = proto.prerequisites
    if list and (data_util.table_contains(list, "sand-processing") or data_util.table_contains(list, "glass-processing")) then
      data_util.tech_remove_prerequisites(name, {"sand-processing", "glass-processing"})
      if name ~= target then data_util.tech_add_prerequisites(name, target) end
    end
  end
  technologies["sand-processing"], technologies["glass-processing"] = nil, nil
end

if mods["Krastorio2"] then
  local logistics = data.raw.technology["basic-logistics"]
  if logistics then logistics.prerequisites = {} end
  data_util.set_primary_category(data.raw.recipe["automation-science-pack"], "basic-crafting")
  data_util.set_primary_category(data.raw.recipe["kr-blank-tech-card"], "basic-crafting")

  merge_ingredients("repair-pack")
  data_util.replace_or_add_ingredient("repair-pack","iron-plate","iron-plate",3)
  data_util.replace_or_add_ingredient("repair-pack","copper-plate","copper-plate",3)

  merge_ingredients("solar-panel")
  data_util.replace_or_add_ingredient("solar-panel", aai_glass_name, aai_glass_name, 10)

  replace_material_research()

  -- Only retire the obsolete laboratory when its last dependency is gone.
  local function retire_laboratory()
    local lab = data.raw.technology["kr-laboratory"]
    if not lab or next(lab.effects or {}) then return end
    for _, tech in pairs(data.raw.technology) do
      if data_util.table_contains(tech.prerequisites or {}, lab.name) then return end
    end
    data.raw.technology[lab.name] = nil
  end

  -- Fuel prerequisite
  if settings["startup"]["aai-fuel-processor"].value then
    data_util.tech_add_prerequisites("kr-fuel", {"fuel-processing"})
  end

  -- AAI Industry locks this behind electricity, but K2 needs it for the Basic Tech Card.
  data_util.enable_recipe("copper-cable")
  data_util.enable_recipe("sand")

  data_util.tech_remove_ingredients("basic-automation", {"automation-science-pack"})
  data_util.tech_remove_prerequisites("basic-automation", {"automation-science-pack"})
  data_util.tech_remove_prerequisites("basic-automation", {"electricity"})
  data_util.remove_ingredient("assembling-machine-1", "iron-plate")
  data_util.replace_or_add_ingredient("assembling-machine-1", "kr-iron-beam", "kr-iron-beam", 3)
  data_util.replace_or_add_ingredient("assembling-machine-1", "iron-gear-wheel", "iron-gear-wheel", 3)

  data_util.tech_add_prerequisites("basic-automation", {"kr-automation-core"})
  data_util.tech_add_prerequisites("kr-basic-fluid-handling", {"electricity"})
  
  -- -- -- Recipes fixes
  data_util.replace_or_add_ingredient("burner-assembling-machine", "motor", "kr-automation-core", 2)

  data_util.replace_or_add_ingredient("electric-mining-drill", "iron-gear-wheel", "iron-gear-wheel", 3)
  data_util.replace_or_add_ingredient("electric-mining-drill", "electric-motor", "electric-motor", 3)

  data_util.remove_ingredient("burner-inserter", "kr-automation-core")

  -- -- -- Entities fixes
  data.raw["lab"]["burner-lab"].inputs = { "kr-basic-tech-card", "automation-science-pack" }

  data_util.tech_remove_prerequisites("automation", {"electronics"})
  data_util.tech_add_prerequisites("automation-2", {"automation"})

  data_util.tech_lock_recipes("logistics", "inserter")

  data_util.tech_add_prerequisites("automation-science-pack", "kr-automation-core")
  data_util.tech_add_prerequisites("kr-automation-core", "burner-mechanics")
  data_util.tech_remove_prerequisites("automation-science-pack", {"automation","kr-laboratory", "burner-mechanics"})
  retire_laboratory()

  data_util.tech_remove_prerequisites("steam-power", {"fluid-handling"})
  data_util.tech_add_prerequisites("steam-power", {"basic-fluid-handling"})

  -- balance electronic circuit recipes
  data_util.remove_ingredient("electronic-circuit", "iron-plate")
  data_util.remove_ingredient("electronic-circuit", "wood")
  data_util.replace_or_add_ingredient("electronic-circuit", "copper-cable", "copper-cable", 3)
  data_util.recipe_set_result_count("electronic-circuit", 1)
  local wooden = data.raw.recipe["electronic-circuit-wood"]
  if wooden then
    data_util.recipe_set_time("electronic-circuit", wooden.energy_required)
    data_util.replace_or_add_ingredient(wooden, "wood", "wood", 3)
    -- Use the updated K2 icon if it is still a single sprite.
    local circuit, wood = data.raw.item["electronic-circuit"], data.raw.item.wood
    if circuit and circuit.icon and wood and wood.icon then
      wooden.icon = nil
      wooden.icons = data_util.sub_icons(circuit.icon, wood.icon)
    end
  end

  -- fix fuel categories
  local vehicle_fuel = data.raw["fuel-category"]["kr-vehicle-fuel"]
  local function accept_vehicle_fuel(machine, field)
    local source = machine and machine[field]
    if not (vehicle_fuel and source and source.type == "burner") then return end
    local copy = table.deepcopy(source)
    data_util.add_fuel_category(copy, vehicle_fuel.name)
    machine[field] = copy
  end
  accept_vehicle_fuel(data.raw["burner-generator"]["burner-turbine"], "burner")
  accept_vehicle_fuel(data.raw["assembling-machine"]["burner-assembling-machine"], "energy_source")
  accept_vehicle_fuel(data.raw.lab["burner-lab"], "energy_source")

  local fuel = data.raw.item["processed-fuel"]
  if fuel and vehicle_fuel then
    fuel.fuel_acceleration_multiplier = 1.2
    fuel.fuel_top_speed_multiplier = 1.05
    fuel.fuel_categories = {"kr-vehicle-fuel"}
  end

  -- Compensate for the processed fuel exploit. Alternative could be to reduce wood flue value.
  -- 40 * 2MJ * 1.1 = in 60s. = 1466 kW
  -- 20 * 2MJ * 1.1 = in 120s. = 366 kW
  -- can get even more energy value with coke recipe.
  -- changes make player choose between energy production at the cost of stone, or free wood but much larger footprint.
  local function grow(recipe, yield, seconds, water, sand)
    if not (recipe and data.raw.fluid.water) then return end
    local batch = {ingredients = recipe.ingredients, results = recipe.results}
    if not data_util.recipe_set_result_count(batch, yield, "wood")
        or not data_util.replace_or_add_ingredient(batch, "water", "water", water, true) then return end
    if sand and (not data.raw.item[aai_sand_name]
        or not data_util.replace_or_add_ingredient(batch, aai_sand_name, aai_sand_name, sand)) then return end
    recipe.results, recipe.ingredients, recipe.energy_required = batch.results, batch.ingredients, seconds
    return true
  end
  local greenhouse = data.raw["assembling-machine"]["kr-greenhouse"]
  local research = data.raw.technology["kr-greenhouse"]
  if greenhouse and data.raw.recipe.wood then
    if research and not research.hidden and research.enabled ~= false and not data.raw.recipe["kr-grow-wood-with-sand"] then
      local sand_wood = table.deepcopy(data.raw.recipe.wood)
      sand_wood.name = "kr-grow-wood-with-sand"
      if grow(sand_wood, 40, 60, 200, 10) then
        data:extend({sand_wood})
        data_util.tech_lock_recipes(research.name, sand_wood.name)
      end
    end
    grow(data.raw.recipe.wood, 20, 120, 800)
    grow(data.raw.recipe["kr-wood-with-fertilizer"], 80, 60, 400, 5)
    greenhouse.energy_usage = "350kW"
  end
  data_util.recipe_set_result_count("kr-fertilizer", 5)

  for i = 0, 9 do
    data_util.recipe_set_result_count("tree-0"..i, 1)
  end

  -- Strike a balance between AAI and K2 choices about the advanced circuit plastic costs
  data_util.replace_or_add_ingredient("kr-electronic-components", "plastic-bar", "plastic-bar", 4)

  -- Strike a balance between AAI and K2 choices about the engine unit recipe
  data_util.tech_add_prerequisites("engine", {"steel-processing"})
  data_util.replace_or_add_ingredient("engine-unit", "iron-plate", "steel-plate", 1)

  data.raw.recipe["chemical-science-pack"].ingredients = {
    {type = "item", name = aai_glass_name, amount = 5},
    {type = "item", name = "engine-unit", amount = 1},
    {type = "item", name = "advanced-circuit", amount = 5},
    {type = "item", name = "kr-blank-tech-card", amount = 5},
    {type = "fluid", name = "sulfuric-acid", amount = 50}
  }
  data.raw.recipe["chemical-science-pack"].results = {
    {type = "item", name = "chemical-science-pack", amount = 5}
  }

  -- need to use assembler (makes burner assembler required to be used at least once)
  local recipes = {"kr-blank-tech-card", "kr-biters-research-data", "kr-matter-research-data", "kr-space-research-data",
    "automation-science-pack", "logistic-science-pack", "military-science-pack", "chemical-science-pack", "production-science-pack", "utility-science-pack"}
  for _, recipe_name in pairs(recipes) do
    local recipe = data.raw.recipe[recipe_name]
    if recipe then
      if (recipe.categories or {"crafting"})[1] == "crafting" then -- Factorio 2.1: main category = categories[1]
        data_util.set_primary_category(recipe, "basic-crafting")
      end
      recipe.always_show_made_in = true
    end
  end

  data_util.techs_add_ingredients({"kr-basic-fluid-handling", "kr-steam-engine", "automation"}, {"automation-science-pack"}, false)
  data_util.tech_remove_ingredients("gun-turret", {"automation-science-pack"})
  data_util.tech_remove_prerequisites ("gun-turret", {"automation-science-pack"})

  -- 3 way compatibility fix with AAI, K2, and Bob's Logistics
  if mods["boblogistics"] then
    data_util.tech_lock_recipes(
      "kr-basic-fluid-handling",
      {
        "bob-valve",
        "copper-pipe",
        "copper-pipe-to-ground",
        "stone-pipe",
        "stone-pipe-to-ground"
      })
  end

end
