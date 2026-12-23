local raw = data.raw
local api, tech = bobmods.lib.recipe, bobmods.lib.tech
local routes = require("prototypes.routes")
local active = routes.active
local function produces(name) return routes.produces(name, "fluid") end

-- The gas route also supplies hard-mode acids and the RTG. Do not tie their
-- research or containers to the existence of a modifiable rocket fuel recipe.
local chemistry = active("bob-nitrogen-processing") or active("bob-chemical-plant")
local nitric = "bob-nitric-oxide"
local hard = settings.startup["bobmods-revamp-hardmode"].value
if chemistry and active("bob-hydrazine") and produces("ammonia") and produces("bob-hydrogen-peroxide")
    and produces("bob-hydrazine") and produces("bob-nitrogen-dioxide") and (not hard or produces(nitric)) then
  tech.add_recipe_unlocks(chemistry.name, {"ammonia", "bob-nitrogen-dioxide"}, true)
  tech.add_prerequisite("bob-hydrazine", chemistry.name)
  if raw.fluid["bob-pure-water"] then api.replace_product("bob-hydrazine", "fluid", "water", "bob-pure-water") end
  if raw.recipe["bob-enriched-fuel-from-hydrazine"] then
    tech.add_recipe_unlock("bob-hydrazine", "bob-enriched-fuel-from-hydrazine")
    if raw.technology.flammables then tech.add_prerequisite("bob-hydrazine", "flammables") end
  end
  bobmods.lib.create_gas_bottle(raw.fluid.ammonia)
  bobmods.lib.create_gas_bottle(raw.fluid["bob-nitrogen-dioxide"])
  if hard then
    if raw.fluid["bob-pure-water"] then api.replace_product(nitric, "fluid", "water", "bob-pure-water") end
    tech.add_recipe_unlock(chemistry.name, nitric)
    bobmods.lib.create_gas_bottle(raw.fluid[nitric])
  end

  local fuel = raw.recipe["rocket-fuel"]
  if fuel and not fuel.hidden and raw.item["rocket-fuel"] and active("rocket-fuel") and produces("bob-dinitrogen-tetroxide")
      and api.set_ingredients(fuel.name, {
        {type = "fluid", name = "bob-hydrazine", amount = 160},
        {type = "fluid", name = "bob-dinitrogen-tetroxide", amount = 80},
      }) then
    fuel.auto_recycle, fuel.allow_productivity = false, false
    api.set_main_category(fuel, "chemistry")
    fuel.crafting_machine_tint = {
      primary = {r = 0.7, g = 0.7, b = 0.3, a = 0}, secondary = {r = 0.5, g = 0.5, b = 0.5, a = 0},
      tertiary = {r = 0.2, g = 1, b = 0.2, a = 0},
    }
    raw.item["rocket-fuel"].fuel_emissions_multiplier = 1.2
    if raw.technology["rocket-silo"] then tech.add_prerequisite("rocket-silo", "rocket-fuel") end
    tech.add_recipe_unlock("rocket-fuel", "bob-dinitrogen-tetroxide")
    tech.add_prerequisite("rocket-fuel", "bob-hydrazine")
  end
end

if not (mods.bobplates and mods["space-age"]) then return end
local function ammonia_icon(name, product, order)
  local recipe = raw.recipe[name]
  if not recipe then return end
  recipe.icon, recipe.icons = nil, {
    {icon = "__base__/graphics/icons/" .. product .. ".png", icon_size = 64},
    {icon = "__bobrevamp__/graphics/icons/ammonia.png", icon_size = 64, scale = 0.25, shift = {-8, -8}},
  }
  if raw["item-subgroup"]["bob-chemical-fuels"] then recipe.subgroup = "bob-chemical-fuels" end
  recipe.order = order
end
ammonia_icon("solid-fuel-from-ammonia", "solid-fuel", "b[fluid-chemistry]-f[solid-fuel-from-ammonia]")
ammonia_icon("ammonia-rocket-fuel", "rocket-fuel", "d[fluid-chemistry]-b[ammonia-rocket-fuel]")
local separation = raw.recipe["ammoniacal-solution-separation"]
if separation then
  separation.icon, separation.icons = nil, {
    {icon = "__space-age__/graphics/icons/fluid/ammoniacal-solution.png", icon_size = 64},
    {icon = "__space-age__/graphics/icons/ice.png", icon_size = 64, scale = 0.25, shift = {-8, 8}},
    {icon = "__bobrevamp__/graphics/icons/ammonia.png", icon_size = 64, scale = 0.25, shift = {8, 8}},
  }
end
