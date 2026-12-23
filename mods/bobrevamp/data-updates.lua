require("prototypes.rocket-fuel-updates")
require("prototypes.rocket-parts-updates")
require("prototypes.hard-mode-updates")
require("prototypes.rtg-updates")

-- The new path takes precedence if both options are selected. Angel's
-- Petrochem sets both oil options to false and manages its own overrides.
local sour = settings.startup["bobmods-revamp-oil"].value
if not (sour or settings.startup["bobmods-revamp-old-oil"].value) then return end
local raw, api, tech = data.raw, bobmods.lib.recipe, bobmods.lib.tech
local routes = require("prototypes.routes")
local active, produces = routes.active, routes.produces
local oil, plant, sulfur = "oil-processing", "bob-chemical-plant", "sulfur-processing"
local chemistry = "bob-chemical-processing-2"
local petroleum, acid = "petroleum-gas", "sulfuric-acid"
local sweet, gas = "bob-petroleum-gas-sweetening", "bob-sour-gas"

if active(plant) and raw.recipe["chemical-plant"] then
  tech.redirect_recipe_unlocks(oil, plant, {"chemical-plant"})
  tech.add_prerequisite(plant, "steel-processing")
  tech.add_prerequisite(plant, "electronics")
  for _, name in ipairs({oil, "lubricant", "plastics", chemistry}) do
    if raw.technology[name] then tech.add_prerequisite(name, plant) end
  end
  if raw.technology[chemistry] then
    tech.redirect_recipe_unlocks(chemistry, plant, {"chemical-plant"})
    tech.redirect_recipe_unlocks(chemistry, "flammables", {"bob-solid-fuel-from-hydrogen"})
    if raw.technology["bob-nitrogen-processing"] then tech.replace_prerequisite("bob-nitrogen-processing", chemistry, plant) end
  end
  if raw.technology[oil] then tech.remove_prerequisite(oil, "steel-processing") end
end
tech.redirect_recipe_unlocks(oil, "flammables", {"solid-fuel-from-petroleum-gas"})
local owner = raw.technology[oil]
if owner then
  owner.icon = "__base__/graphics/technology/oil-processing.png"
  tech.set_science_pack_count(oil, 30)
end
local basic = raw.recipe["basic-oil-processing"]
local product = basic and basic.results and basic.results[1]
if product and product.type == "fluid" and product.name == petroleum and product.amount == 45 then
  local results = api.prepare_fixed_yield(basic, petroleum, 70, "fluid")
  if results then basic.results = results end
end
if raw.recipe["coal-liquefaction"] then
  api.set_ingredient("coal-liquefaction", {type = "fluid", name = "heavy-oil", amount = 10})
end
if raw.technology["fluid-handling"] then
  tech.replace_prerequisite("fluid-handling", oil, "steel-processing")
  tech.set_science_pack_count("fluid-handling", 30)
end
if raw.fluid["bob-chlorine"] and raw.recipe["plastic-bar"] and active("bob-electrolysis-2")
    and api.replace_ingredient("plastic-bar", "coal", "bob-chlorine") then
  tech.add_prerequisite("plastics", "bob-electrolysis-2")
end

-- A replacement must actually yield the material and have a live owner
-- before retiring the ordinary route. Do not select by prototype name alone.
local function grant(name, kind, output)
  if not (active(sulfur) and produces(name, kind, output)) then return false end
  tech.add_recipe_unlock(sulfur, name)
  return true
end
if raw.recipe[acid] and raw.fluid["bob-sulfur-dioxide"] and grant("bob-sulfuric-acid-2", "fluid", acid) then
  for name, technology in pairs(raw.technology) do
    if technology.effects then tech.remove_recipe_unlock(name, acid) end
  end
  api.hide(acid)
end
local alternative
if not sour then
  alternative = grant("bob-oil-processing-with-sulfur", "item", "sulfur")
  if raw.fluid["bob-sulfur-dioxide"] and active(sulfur) then
    tech.add_recipe_unlocks(sulfur, {"bob-oil-processing-with-sulfur-dioxide", "bob-oil-processing-with-sulfur-dioxide-2",
      "bob-oil-processing-with-sulfur-dioxide-3"})
  end
else
  local sweetening = raw.recipe[sweet]
  if not (active(oil) and raw.fluid[gas] and not raw.fluid[gas].hidden and produces(sweet, "fluid", petroleum)
      and routes.contains(sweetening.ingredients, "fluid", gas)) then return end
  tech.add_recipe_unlock(oil, sweet)
  local fuel = raw.recipe["bob-solid-fuel-from-sour-gas"]
  if fuel then
    if active("flammables") then tech.add_recipe_unlock("flammables", fuel.name) end
    if raw["item-subgroup"]["bob-chemical-fuels"] then fuel.subgroup = "bob-chemical-fuels" end
  end
  bobmods.lib.create_gas_bottle(raw.fluid[gas])
  routes.add_byproduct(sweetening, {type = "fluid", name = "bob-hydrogen-sulfide", amount = 15})
  for name, recipe in pairs(raw.recipe) do
    -- Even if another integration reclassifies the sweetener, never rewrite
    -- its petroleum output back to its own feedstock.
    if name ~= sweet and api.get_category(recipe) == oil and routes.contains(recipe.results, "fluid", petroleum) then
      api.replace_product(name, "fluid", petroleum, gas)
    end
  end
  alternative = grant("bob-sulfur-2", "item", "sulfur") or grant("bob-sulfur-3", "item", "sulfur")
end
if alternative and raw.recipe.sulfur then
  tech.remove_recipe_unlock(sulfur, "sulfur")
  if owner then tech.remove_recipe_unlock(oil, "sulfur") end
  api.hide("sulfur")
end
