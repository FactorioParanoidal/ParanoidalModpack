local parts = require("prototypes.recipes.parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid
local gas_icon = angelsmods.functions.create_gas_recipe_icon
local violet = "clowns-catalyst-metal-violet"
local badge = "__paranoidal-clowns__/graphics/icons/catalyst-metal-violet.png"
local electrolyser = "angels-petrochem-electrolyser"

-- Water alone uses a tinted electrolyser. The pack lengthens only the
-- hydrogen route in final fixes. Carriers here are ordinary item results.
local function catalytic(source, gas, amount, bands, order)
  local water = source == "water"
  local feed = water and "angels-water-purified" or "angels-gas-compressed-air"
  local product = "angels-gas-" .. gas
  local name = "catalytic-" .. source .. "-separation-" .. gas
  return recipe(name, water and electrolyser or "chemistry", "clowns-electrolysis", 2, order, {
    ingredients = {fluid(feed, 1000), item(violet, 1)},
    results = {fluid(product, amount), item("angels-catalyst-metal-carrier", 1)},
    icons = gas_icon({product}, bands, {{badge, icon_size = 32}}),
    crafting_machine_tint = water and {
      primary = {r = 1, g = 0, b = 0, a = 0}, secondary = {r = 1, g = 1, b = 1, a = 0},
      tertiary = {r = 167 / 255, g = 75 / 255, b = 5 / 255, a = 0},
    } or nil,
  })
end

local function acid(name, gas, bands, order, ...)
  return recipe(name .. "-separation", electrolyser, "clowns-electrolysis", 2, order, {
    ingredients = {fluid("angels-liquid-" .. name, 100)},
    results = {fluid(gas, 40), fluid("angels-gas-hydrogen", 60)},
    icons = gas_icon({gas, "angels-gas-hydrogen"}, bands, ...),
  })
end

data:extend({
  catalytic("water", "oxygen", 800, "OOH", "a"),
  catalytic("water", "hydrogen", 1200, "HHO", "b"),
  catalytic("air", "nitrogen", 1000, "NNO", "d"),
  catalytic("air", "oxygen", 1000, "OON", "c"),
  acid("hydrochloric-acid", "angels-gas-chlorine", "CHOc", "e"),
  acid("hydrofluoric-acid", "clowns-gas-fluorine", "FHH", "f", {"angels-liquid-hydrofluoric-acid"}),
  recipe(violet, "crafting-with-fluid", "angels-petrochem-catalysts", 2, "f[catalyst-metal-violet]", {
    ingredients = {
      item("angels-catalyst-metal-carrier", 10),
      item(clowns.special_vanilla and "angels-solid-sodium" or "angels-platinum-ore", 1),
      fluid("clowns-liquid-mercury", 10),
    },
    results = {item(violet, 10)}, icon = badge, icon_size = 32,
  }),
})
