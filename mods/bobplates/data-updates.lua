require("prototypes.recipe.entity-recipe-updates")
require("prototypes.technology-updates")
require("prototypes.aai-integration")

data.raw.character.character.inventory_size = settings.startup["bobmods-plates-inventorysize"].value

if data.raw["god-controller"] and data.raw["god-controller"]["default"] then
  data.raw["god-controller"]["default"].inventory_size = settings.startup["bobmods-plates-inventorysize"].value
end

--Sulfur update
data.raw.recipe["sulfur"].allow_productivity = false
data.raw.recipe["sulfuric-acid"].allow_productivity = false

require("prototypes.electrolysis-updates")

data.raw.item["battery"].icon = "__bobplates__/graphics/icons/battery.png"
data.raw.item["battery"].icon_size = 64

-- small storage tank recipe move.
if mods["boblogistics"] then
  bobmods.lib.item.set_subgroup("bob-small-storage-tank", "bob-storage-tank")
  bobmods.lib.item.set_subgroup("bob-small-inline-storage-tank", "bob-storage-tank")
end

bobmods.lib.machine.type_if_add_category("assembling-machine", "chemistry", "bob-distillery") -- Adds distilling recipies to chemical plants
if not data.raw.furnace["bob-distillery"] then
  bobmods.lib.machine.type_if_add_category("assembling-machine", "crafting-with-fluid", "bob-distillery") -- Adds distilling recipies to assembling machines that can handle fluids
end

-- Keep the existing recipe object, any secondary routes and other products.
-- Never change its inputs without a unique fixed steel yield to resize.
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local steel = data.raw.recipe["steel-plate"]
local cheap = settings.startup["bobmods-plates-cheapersteel"].value
local results = api.prepare_fixed_yield(steel, "steel-plate", cheap and 1 or 2)
if results and api.set_ingredients(steel.name, {
  {type = "item", name = "iron-plate", amount = cheap and 2 or 5},
  {type = "fluid", name = "bob-oxygen", amount = cheap and 10 or 50},
}) then
  steel.results, steel.energy_required = results, cheap and 3.2 or 16
  steel.enabled, steel.allow_decomposition, steel.allow_productivity = false, false, true
  api.set_main_category(steel, "bob-chemical-furnace")
  tech.add_prerequisite("steel-processing", "bob-electrolysis-1")
  tech.add_prerequisite("steel-processing", "bob-chemical-processing-1")
end

if settings.startup["bobmods-plates-batteryupdate"].value and data.raw.technology.battery
    and data.raw.technology["bob-lead-processing"] and api.set_ingredients("battery", {
      {type = "item", name = "bob-lead-plate", amount = 2},
      {type = "fluid", name = "sulfuric-acid", amount = 20},
      {type = "item", name = "steel-plate", amount = 1},
    }) then
  tech.add_prerequisite("battery", "sulfur-processing")
  tech.add_prerequisite("battery", "bob-lead-processing")
end

--Nuclear fuel update.
data.raw.item["uranium-fuel-cell"].fuel_glow_color = { r = 0, g = 1, b = 0 }
bobmods.lib.item.set_subgroup("uranium-fuel-cell", "bob-fuel-cells")
bobmods.lib.item.set_subgroup("depleted-uranium-fuel-cell", "bob-fuel-cells")
bobmods.lib.recipe.set_subgroup("nuclear-fuel-reprocessing", "bob-fuel-cells")
bobmods.lib.item.set_subgroup("uranium-235", "bob-nuclear")
bobmods.lib.item.set_subgroup("uranium-238", "bob-nuclear")
bobmods.lib.recipe.set_subgroup("uranium-processing", "bob-nuclear")
bobmods.lib.recipe.set_subgroup("kovarex-enrichment-process", "bob-nuclear")

bobmods.lib.recipe.disallow_productivity("uranium-fuel-cell")
local fuel_cell = data.raw.recipe["uranium-fuel-cell"]
local bill = api.prepare_changes(fuel_cell, {
  {"remove", "iron-plate"},
  {"add", {type = "item", name = "bob-empty-nuclear-fuel-cell", amount = 10, ignored_by_stats = 10}},
})
if bill then fuel_cell.ingredients = bill end

data.raw.technology["nuclear-fuel-reprocessing"].icon =
  "__bobplates__/graphics/icons/technology/uranium-nuclear-fuel-reprocessing-new.png"
data.raw.technology["nuclear-fuel-reprocessing"].icon_size = 128

data.raw.recipe["nuclear-fuel-reprocessing"].icon = "__bobplates__/graphics/icons/nuclear/nuclear-fuel-reprocessing.png"
data.raw.recipe["nuclear-fuel-reprocessing"].icon_size = 32

-- #427 Since we initialize crafting_machine_tint in the earlier data stage, another mod may have modified the recipe in between.
if data.raw.recipe["nuclear-fuel-reprocessing"].crafting_machine_tint then
  local reprocessing = data.raw.recipe["nuclear-fuel-reprocessing"]
  reprocessing.crafting_machine_tint = table.deepcopy(reprocessing.crafting_machine_tint)
  reprocessing.crafting_machine_tint.secondary = { r = 1, g = 0.7, b = 0 } -- plutonium glow
end

data.raw.recipe["nuclear-fuel-reprocessing"].energy_required = 120 --up from 60
bobmods.lib.recipe.add_ingredient(
  "nuclear-fuel-reprocessing",
  { type = "item", name = "depleted-uranium-fuel-cell", amount = 5 }
) -- +5 from base
bobmods.lib.recipe.set_result(
  "nuclear-fuel-reprocessing",
  { type = "item", name = "uranium-238", amount = 6, ignored_by_productivity = 5 }
)

bobmods.lib.recipe.add_result("nuclear-fuel-reprocessing", {
  type = "item",
  name = "bob-empty-nuclear-fuel-cell",
  amount = 10,
  ignored_by_productivity = 10,
  ignored_by_stats = 10,
})
bobmods.lib.recipe.add_result(
  "nuclear-fuel-reprocessing",
  { type = "item", name = "uranium-235", amount = 1, independent_probability = 0.2 }
)
bobmods.lib.recipe.add_result(
  "nuclear-fuel-reprocessing",
  { type = "item", name = "bob-plutonium-239", amount = 1, independent_probability = 0.8 }
)
bobmods.lib.recipe.add_result("nuclear-fuel-reprocessing", { type = "item", name = "bob-fusion-catalyst", amount = 1 })

-- If Bob's Power is adding higher tier Reactors, then make T2 Thorium and T3 Deuterium
if mods["bobpower"] and settings.startup["bobmods-power-nuclear"].value then
  -- T1: Uranium
  data.raw.item["nuclear-reactor"].localised_name = { "entity-name.bob-uranium-reactor" }
  data.raw.reactor["nuclear-reactor"].localised_name = { "entity-name.bob-uranium-reactor" }
  data.raw["fuel-category"]["nuclear"].localised_name = { "fuel-category-name.uranium" }
  data.raw.reactor["nuclear-reactor"].localised_description =
    { "", { "entity-description.bob-uranium-reactor" }, { "entity-description.bob-reactor-max-temperature", "1000" } }

  -- T2: Thorium
  local thorium = data.raw.reactor["bob-nuclear-reactor-2"]
  thorium.energy_source = table.deepcopy(thorium.energy_source)
  thorium.energy_source.fuel_categories = { "bob-thorium" }
  data.raw.reactor["bob-nuclear-reactor-2"].localised_name = { "entity-name.bob-thorium-reactor" }
  data.raw.reactor["bob-nuclear-reactor-2"].localised_description =
    { "", { "entity-description.bob-thorium-reactor" }, { "entity-description.bob-reactor-max-temperature", "1250" } }
  data.raw.reactor["bob-nuclear-reactor-2"].default_fuel_glow_color = { r = 1.0, g = 1.0, b = 0.0 }
  data.raw.reactor["bob-nuclear-reactor-2"].icon = "__bobplates__/graphics/icons/nuclear/thorium-reactor.png"

  data.raw.item["bob-thorium-fuel-cell"].fuel_categories = {"bob-thorium"}
  data.raw.item["bob-thorium-plutonium-fuel-cell"].fuel_categories = {"bob-thorium"}

  data.raw.item["bob-nuclear-reactor-2"].localised_name = { "entity-name.bob-thorium-reactor" }
  data.raw.item["bob-nuclear-reactor-2"].icon = "__bobplates__/graphics/icons/nuclear/thorium-reactor.png"

  bobmods.lib.recipe.remove_ingredient("bob-nuclear-reactor-2", "nuclear-reactor")

  data.raw.technology["bob-nuclear-power-2"].icon = "__bobplates__/graphics/icons/technology/thorium-nuclear-power.png"
  data.raw.technology["bob-nuclear-power-2"].icon_size = 128

  -- T3: Deuterium
  local deuterium = data.raw.reactor["bob-nuclear-reactor-3"]
  deuterium.energy_source = table.deepcopy(deuterium.energy_source)
  deuterium.energy_source.fuel_categories = { "bob-deuterium" }
  data.raw.reactor["bob-nuclear-reactor-3"].localised_name = { "entity-name.bob-deuterium-reactor" }
  data.raw.reactor["bob-nuclear-reactor-3"].localised_description =
    { "", { "entity-description.bob-deuterium-reactor" }, { "entity-description.bob-reactor-max-temperature", "1500" } }

  data.raw.item["bob-deuterium-fuel-cell"].fuel_categories = {"bob-deuterium"}
  data.raw.item["bob-deuterium-fuel-cell-2"].fuel_categories = {"bob-deuterium"}

  data.raw.item["bob-nuclear-reactor-3"].localised_name = { "entity-name.bob-deuterium-reactor" }

  bobmods.lib.recipe.remove_ingredient("bob-nuclear-reactor-3", "bob-nuclear-reactor-2")

  data.raw.technology["bob-nuclear-power-3"].icon_size = 128

  if
    settings.startup["bobmods-plates-bluedeuterium"]
    and settings.startup["bobmods-plates-bluedeuterium"].value == true
  then
    data.raw.reactor["bob-nuclear-reactor-3"].default_fuel_glow_color = { r = 0, g = 0.7, b = 1 }
    data.raw.reactor["bob-nuclear-reactor-3"].icon = "__bobplates__/graphics/icons/nuclear/deuterium-reactor-blue.png"
    data.raw.item["bob-nuclear-reactor-3"].icon = "__bobplates__/graphics/icons/nuclear/deuterium-reactor-blue.png"
    data.raw.technology["bob-nuclear-power-3"].icon =
      "__bobplates__/graphics/icons/technology/deuterium-nuclear-power-blue.png"
  else
    data.raw.reactor["bob-nuclear-reactor-3"].default_fuel_glow_color = { r = 1, g = 0, b = 0.57 }
    data.raw.reactor["bob-nuclear-reactor-3"].icon = "__bobplates__/graphics/icons/nuclear/deuterium-reactor.png"
    data.raw.item["bob-nuclear-reactor-3"].icon = "__bobplates__/graphics/icons/nuclear/deuterium-reactor.png"
    data.raw.technology["bob-nuclear-power-3"].icon =
      "__bobplates__/graphics/icons/technology/deuterium-nuclear-power.png"
  end

  if mods["recycler"] then
    bobmods.lib.recipe.update_recycling_recipe_single("bob-nuclear-reactor-2", true)
    bobmods.lib.recipe.update_recycling_recipe_single("bob-nuclear-reactor-3", true)
  end
end

data.raw.item["nuclear-fuel"].fuel_acceleration_multiplier = 2
data.raw.item["nuclear-fuel"].fuel_top_speed_multiplier = 1.25
data.raw.item["nuclear-fuel"].fuel_emissions_multiplier = 5
data.raw.item["nuclear-fuel"].fuel_glow_color = { r = 0.5, g = 1, b = 0.5 }

data.raw["item-subgroup"]["fill-barrel"].group = "fluids"
data.raw["item-subgroup"]["empty-barrel"].group = "fluids"
data.raw["item-subgroup"]["barrel"].group = "fluids"

if data.raw["item-subgroup"]["bob-alien-artifact"] then
  data.raw["item-subgroup"]["bob-alien-artifact"].group = "bob-resource-products"
end

-- Assign special containers first. Only the remaining Base conversions
-- travel from fluid handling to barrel processing; preserve recipe order.
for _, name in ipairs({
  "bob-hydrogen", "bob-oxygen", "bob-nitrogen", "bob-chlorine", "bob-hydrogen-chloride",
  "bob-nitrogen-dioxide", "bob-sulfur-dioxide", "bob-deuterium", "bob-hydrogen-sulfide", "petroleum-gas",
}) do bobmods.lib.create_gas_bottle(data.raw.fluid[name]) end
for _, name in ipairs({
  "bob-liquid-fuel", "bob-ferric-chloride-solution", "sulfuric-acid", "bob-nitric-acid", "bob-sulfuric-nitric-acid",
  "bob-alien-acid", "bob-alien-explosive", "bob-alien-poison", "bob-alien-fire", "bob-tungstic-acid",
}) do bobmods.lib.create_fluid_canister(data.raw.fluid[name]) end

local barrel_recipes = {}
local barrel_owner = data.raw.technology["bob-fluid-barrel-processing"]
local barrel_ready = barrel_owner and not barrel_owner.hidden and barrel_owner.enabled ~= false
  and barrel_owner.max_level ~= "infinite" and data.raw["recipe-category"].barrelling
local function container_pair(rows, fluid, barrel)
  local found_fluid, found_barrel = false, false
  for _, row in ipairs(rows or {}) do
    local name = row.name or row[1]
    if row.type == "fluid" and name == fluid then found_fluid = true
    elseif (row.type or "item") == "item" and name == barrel then found_barrel = true end
  end
  return found_fluid and found_barrel
end
local function package_present(rows, fluid)
  local full = fluid .. "-barrel"
  for _, row in ipairs(rows or {}) do
    if (row.type or "item") == "item" and (row.name or row[1]) == full then return true end
  end
end
local function conversion(recipe, name)
  local base = name:sub(1, -8)
  if data.raw.fluid[base] and container_pair(recipe.ingredients, base, "barrel")
      and package_present(recipe.results, base) then return true end
  local fill = base:match("^fill%-(.+)$")
  if fill and data.raw.fluid[fill] and container_pair(recipe.ingredients, fill, "barrel")
      and package_present(recipe.results, fill) then return true end
  local empty = base:match("^empty%-(.+)$")
  return empty and data.raw.fluid[empty] and container_pair(recipe.results, empty, "barrel")
    and package_present(recipe.ingredients, empty)
end
if barrel_ready then
  for name, recipe in pairs(data.raw.recipe) do
    if name:sub(-7) == "-barrel" and api.get_category(recipe) == "crafting-with-fluid" and conversion(recipe, name) then
      api.set_main_category(recipe, "barrelling")
      barrel_recipes[#barrel_recipes + 1] = name
    end
  end
  tech.transfer_recipe_unlocks("fluid-handling", barrel_owner.name, barrel_recipes)
  tech.add_prerequisite("cliff-explosives", barrel_owner.name)
  tech.redirect_recipe_unlocks("fluid-handling", barrel_owner.name, {"barrel"})
end

if settings.startup["bobmods-plates-vanillabarrelling"].value == true then
  bobmods.lib.machine.type_if_add_category("assembling-machine", "crafting-with-fluid", "barrelling") -- Adds barrelling to assembling machines
  bobmods.lib.machine.type_if_add_category("assembling-machine", "crafting-with-fluid", "bob-air-pump") -- Adds barrelling to assembling machines
end

if bobmods.greenhouse then
  bobmods.lib.recipe.replace_ingredient("bob-polishing-wheel", "plastic-bar", "wood")
end

if settings.startup["bobmods-plates-purewater"].value == true then
  for _, name in ipairs({"bob-water-electrolysis", "bob-salt-water-electrolysis", "bob-lithium-perchlorate"}) do
    bobmods.lib.recipe.replace_ingredient(name, "water", "bob-pure-water", "fluid")
  end
  bobmods.lib.recipe.replace_product("bob-heavy-water", "fluid", "water", "bob-pure-water")

  bobmods.lib.tech.add_recipe_unlock("bob-electrolysis-1", "bob-distillery")
  bobmods.lib.tech.add_recipe_unlock("bob-electrolysis-1", "bob-pure-water")
  if not mods["space-age"] then
    bobmods.lib.tech.add_recipe_unlock("bob-electrolysis-1", "bob-pure-water-from-lithia")
  end
end

data.raw.fluid["petroleum-gas"].gas_temperature = -42
data.raw.fluid["petroleum-gas"].flow_color = { r = 0.6, g = 0.2, b = 0.6 }

data.raw.fluid["crude-oil"].fuel_value = "1.9MJ" --"3.8MJ"
data.raw.fluid["crude-oil"].emissions_multiplier = 10
data.raw.fluid["light-oil"].fuel_value = "1.5MJ" --"3MJ"
data.raw.fluid["light-oil"].emissions_multiplier = 2
data.raw.fluid["heavy-oil"].fuel_value = "1MJ" --"2MJ"
data.raw.fluid["heavy-oil"].emissions_multiplier = 3
data.raw.fluid["petroleum-gas"].fuel_value = "1.2MJ" --"4.6MJ"

data.raw.item["coal"].fuel_emissions_multiplier = 2
data.raw.item["solid-fuel"].fuel_emissions_multiplier = 0.8
data.raw.item["rocket-fuel"].fuel_emissions_multiplier = 1.2
data.raw.item["nuclear-fuel"].fuel_emissions_multiplier = 5

-- Weight changes
data.raw.item["iron-plate"].weight = 1000
data.raw.item["copper-plate"].weight = 1000
data.raw.item["steel-plate"].weight = 2500
data.raw.item["wood"].weight = 2500
data.raw.item["electric-engine-unit"].weight = 5000

if not bobmods.ores.cobalt.enabled then
  bobmods.lib.tech.remove_recipe_unlock("bob-cobalt-processing", "bob-cobalt-oxide")
  bobmods.lib.recipe.hide("bob-cobalt-oxide")
end

--Intermediate reorganization
data.raw["item-group"].fluids.icon = "__bobplates__/graphics/icons/technology/fluids.png"
data.raw["item-group"].fluids.icon_size = 64
data.raw["item-subgroup"]["fluid-recipes"].group = "fluids"
data.raw["item-subgroup"]["science-pack"].order = "a"
data.raw["item-subgroup"]["intermediate-product"].order = "c"

data.raw.item["solid-fuel"].subgroup = "bob-chemical-fuels"
data.raw.item["rocket-fuel"].subgroup = "bob-chemical-fuels"
data.raw.item["nuclear-fuel"].subgroup = "bob-chemical-fuels"
data.raw.item["iron-plate"].subgroup = "bob-material"
data.raw.item["copper-plate"].subgroup = "bob-material"
data.raw.item["steel-plate"].subgroup = "bob-material"
data.raw.item["plastic-bar"].subgroup = "bob-resource-chemical"
data.raw.item["uranium-fuel-cell"].order = "r[uranium-processing]-a[uranium-fuel-cell]"
data.raw.item["nuclear-fuel"].subgroup = "bob-chemical-fuels"
data.raw.item["nuclear-fuel"].order = "e[nuclear-fuel]"
data.raw.item["iron-gear-wheel"].subgroup = "bob-gears"
data.raw.item["battery"].subgroup = "intermediate-product"
data.raw.item["explosives"].subgroup = "intermediate-product"
data.raw.item["explosives"].order = "b[chemistry]-a[explosives]"
data.raw.item["sulfur"].subgroup = "bob-resource-chemical"
data.raw.item["sulfur"].order = "f[sulfur]"
if mods["bobgreenhouse"] then
  data.raw.item["bob-wood-pellets"].subgroup = "bob-chemical-fuels"
  data.raw.item["bob-seedling"].subgroup = "bob-resource"
  data.raw.recipe["bob-basic-greenhouse-cycle"].subgroup = "bob-resource"
  data.raw.recipe["bob-advanced-greenhouse-cycle"].subgroup = "bob-resource"
  data.raw.recipe["bob-basic-greenhouse-cycle"].order = "b[greenhouse-cycle-1]"
  data.raw.recipe["bob-advanced-greenhouse-cycle"].order = "b[greenhouse-cycle-2]"
end
data.raw.item["wood"].subgroup = "bob-resource"
data.raw.capsule["raw-fish"].subgroup = "bob-resource"

data.raw.recipe["solid-fuel-from-heavy-oil"].subgroup = "bob-chemical-fuels"
data.raw.recipe["solid-fuel-from-light-oil"].subgroup = "bob-chemical-fuels"
data.raw.recipe["solid-fuel-from-petroleum-gas"].subgroup = "bob-chemical-fuels"
data.raw.recipe["nuclear-fuel"].subgroup = "bob-chemical-fuels"
data.raw.recipe["nuclear-fuel"].order = "e[nuclear-fuel]"
data.raw.recipe["iron-plate"].subgroup = "bob-material-smelting"
data.raw.recipe["copper-plate"].subgroup = "bob-material-smelting"
data.raw.recipe["steel-plate"].subgroup = "bob-material-smelting"
data.raw.recipe["plastic-bar"].subgroup = "bob-resource-chemical"
data.raw.recipe["uranium-fuel-cell"].subgroup = "bob-fuel-cells"
data.raw.recipe["nuclear-fuel-reprocessing"].order = "r[uranium-processing]-b[reprocessing]"

for _, recipe_name in pairs({
  "advanced-oil-processing",
  "basic-oil-processing",
  "bob-oil-processing",
  "bob-carbon-dioxide-oil-processing",
  "coal-liquefaction",
}) do
  local recipe = data.raw.recipe[recipe_name]
  if recipe then
    recipe.subgroup = "bob-fluid-oil"
  end
end

-- Base game updates

if not mods["space-age"] then
  bobmods.lib.recipe.replace_ingredient("rocket-silo", "processing-unit", "bob-advanced-processing-unit")
  bobmods.lib.recipe.replace_ingredient("rocket-part", "processing-unit", "bob-advanced-processing-unit")
  bobmods.lib.recipe.replace_ingredient("cargo-landing-pad", "processing-unit", "bob-advanced-processing-unit")
  bobmods.lib.recipe.replace_ingredient("satellite", "processing-unit", "bob-advanced-processing-unit")
  bobmods.lib.tech.add_prerequisite("rocket-silo", "bob-advanced-processing-unit")
end

local module_recipes = {"speed-module-3", "efficiency-module-3", "productivity-module-3"}
if mods.quality then module_recipes[#module_recipes + 1] = "quality-module-3" end
for _, name in ipairs(module_recipes) do
  bobmods.lib.recipe.replace_ingredient(name, "advanced-circuit", "bob-advanced-processing-unit", "item")
  bobmods.lib.tech.add_prerequisite(name, "bob-advanced-processing-unit")
end

if mods["recycler"] then
  bobmods.lib.recipe.update_recycling_recipe({
    "bob-air-pump",
    "bob-air-pump-2",
    "bob-air-pump-3",
    "bob-air-pump-4",
    "bob-water-pump",
    "bob-water-pump-2",
    "bob-water-pump-3",
    "bob-water-pump-4",
    "bob-void-pump",
    "bob-distillery",
    "bob-electrolyser",
    "stone-furnace",
    "steel-furnace",
    "electric-furnace",
    "bob-stone-mixing-furnace",
    "bob-steel-mixing-furnace",
    "bob-electric-mixing-furnace",
    "bob-stone-chemical-furnace",
    "bob-steel-chemical-furnace",
    "bob-electric-chemical-furnace",
    "bob-polishing-wheel",
    "bob-battery-2",
    "bob-battery-3",
    "battery",
    "cargo-landing-pad",
    "rocket-silo",
  })
  bobmods.lib.recipe.update_recycling_recipe(module_recipes)
  if not mods["space-age"] then
    bobmods.lib.recipe.update_recycling_recipe({
      "satellite",
    })
  end
end

if mods["space-age"] then
  local name = "bob-lithia-water"
  local barrel = name .. "-barrel"
  for _, kind in ipairs({"fluid", "resource", "item", "recipe"}) do
    local prototype = data.raw[kind] and data.raw[kind][kind == "item" and barrel or name]
    if prototype then prototype.hidden = true end
  end
  for _, id in ipairs({barrel, "fill-" .. barrel, "empty-" .. barrel}) do
    if data.raw.recipe[id] then data.raw.recipe[id].hidden = true end
    tech.remove_recipe_unlock("bob-fluid-barrel-processing", id)
    tech.remove_recipe_unlock("fluid-handling", id)
  end
end
