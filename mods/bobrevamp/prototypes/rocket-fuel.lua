local raw = data.raw
if not (raw.fluid["bob-hydrogen"] and raw.fluid["bob-oxygen"] and raw.fluid["bob-nitrogen"]) then return end
local hard = settings.startup["bobmods-revamp-hardmode"].value
local icons = "__bobrevamp__/graphics/icons/"
local function gas_icon(id)
  if id == "nitrogen-dioxide" then return "__boblibrary__/graphics/icons/nitrogen-dioxide.png" end
  return icons .. id .. ".png"
end
local function gas(name, id, boiling, base, flow, temperature, order)
  -- In particular Space Age can already own ammonia and Plates supplies NO2.
  if raw.fluid[name] then return end
  local fluid = {
    type = "fluid", name = name, icon = gas_icon(id), icon_size = 64,
    subgroup = "fluid", order = "a[fluid]-g[" .. (order or id) .. "]",
    default_temperature = temperature or 15, max_temperature = 100, heat_capacity = "1kJ",
    base_color = base, flow_color = flow, gas_temperature = boiling,
  }
  if name == "bob-hydrazine" then fluid.emissions_multiplier, fluid.fuel_value = 1.2, "340kJ" end
  data:extend({fluid})
end
local function color(r, g, b) return {r = r, g = g, b = b} end
gas("ammonia", "ammonia", -34, color(0.5, 0.5, 1), color(0.5, 0.5, 1))
gas("bob-dinitrogen-tetroxide", "dinitrogen-tetroxide", 21, color(0.7, 0.7, 0.3), color(0.3, 0.3, 0.7))
gas("bob-hydrazine", "hydrazine", 114, color(0.5, 0.5, 1), color(0.3, 0.3, 0))
gas("bob-hydrogen-peroxide", "hydrogen-peroxide", 150, color(0.5, 0.5, 1), color(0.7, 0.7, 0.7))
gas("bob-nitrogen-dioxide", "nitrogen-dioxide", -12, color(0.8, 0, 1), color(0.8, 0, 1), 25, "bob-nitrogen-dioxide")
if hard then gas("bob-nitric-oxide", "nitric-oxide", -152, color(0.5, 0, 1), color(1, 0.2, 0)) end

local function fluid(name, amount) return {type = "fluid", name = name, amount = amount} end
local function tint(r, g, b) return {r = r, g = g, b = b, a = 0} end
local function colors(primary, secondary, tertiary)
  return {primary = primary, secondary = secondary, tertiary = tertiary}
end
local function synthesis(name, id, ingredients, amount, water, palette, order)
  if raw.recipe[name] then return end
  local results = {fluid(name, amount)}
  if water then results[2] = fluid("water", water) end
  data:extend({{
    type = "recipe", name = name, icon = gas_icon(id), icon_size = 64,
    order = "b[fluid-chemistry]-b[" .. (order or id) .. "]", energy_required = 1,
    categories = {"chemistry"}, subgroup = "fluid-recipes", enabled = false,
    ingredients = ingredients, results = results, main_product = name, crafting_machine_tint = palette,
  }})
end
synthesis("ammonia", "ammonia", {fluid("bob-nitrogen", 10), fluid("bob-hydrogen", 24)}, 20, nil,
  colors(tint(0, 0, 1), tint(0.7, 0.7, 0.7), tint(0.5, 0.5, 1)))
synthesis("bob-hydrogen-peroxide", "hydrogen-peroxide", {fluid("bob-hydrogen", 16), fluid("bob-oxygen", 20)}, 8, nil,
  colors(tint(0.7, 0.7, 0.7), tint(0.8, 0, 0), tint(0, 0.5, 1)))
synthesis("bob-hydrazine", "hydrazine", {fluid("ammonia", 20), fluid("bob-hydrogen-peroxide", 4)}, 8, 4,
  colors(tint(0.5, 0.5, 1), tint(0.7, 0.7, 0.7), tint(0, 0.5, 1)))
synthesis("bob-dinitrogen-tetroxide", "dinitrogen-tetroxide", {fluid("bob-nitrogen-dioxide", 20)}, 8, nil,
  colors(tint(0.8, 0, 1), tint(0.7, 0.7, 0.7), tint(0.7, 0.7, 0.3)))
if hard then
  synthesis("bob-nitric-oxide", "nitric-oxide", {fluid("ammonia", 20), fluid("bob-oxygen", 25)}, 20, 12,
    colors(tint(0.5, 0, 1), tint(0.8, 0, 0), tint(1, 0.2, 0)))
end
local dioxide = "bob-nitrogen-dioxide"
local reactants = hard and {fluid("bob-nitric-oxide", 20), fluid("bob-oxygen", 10)}
  or {fluid("bob-nitrogen", 10), fluid("bob-oxygen", 20)}
if hard and raw.recipe[dioxide] and mods.bobplates then
  -- Plates owns this prototype. Change only the hard-mode inputs, retaining
  -- its products, icons, category, flags and any product quality filters.
  bobmods.lib.recipe.set_ingredients(dioxide, reactants)
else
  synthesis(dioxide, "nitrogen-dioxide", reactants, 20, nil,
    colors(tint(0, 0, 1), tint(0.7, 0, 0), tint(0.8, 0, 1)), dioxide)
end
if bobmods.plates and bobmods.plates.make_void_fluid_recipe and not raw.recipe["void-ammonia"] then
  bobmods.plates.make_void_fluid_recipe("ammonia", 25, 15)
end
if raw.item["bob-enriched-fuel"] then
  data:extend({{
    type = "recipe", name = "bob-enriched-fuel-from-hydrazine", categories = {"chemistry"}, enabled = false,
    energy_required = 12, ingredients = {fluid("bob-hydrazine", 100), {type = "item", name = "solid-fuel", amount = 1}},
    results = {{type = "item", name = "bob-enriched-fuel", amount = 1}},
    subgroup = "bob-chemical-fuels", order = "d[bob-enriched-fuel]-2",
    crafting_machine_tint = colors(tint(0.9, 0.9, 0.9), tint(0.8, 0.8, 0.8), tint(1, 1, 1)),
  }})
end
data:extend({{
  type = "technology", name = "bob-hydrazine", icon = icons .. "technology/hydrazine.png", icon_size = 128,
  prerequisites = {}, effects = {{type = "unlock-recipe", recipe = "bob-hydrazine"},
    {type = "unlock-recipe", recipe = "bob-hydrogen-peroxide"}},
  unit = {count = 200, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}}, time = 30},
  order = "d-b-b6",
}})
