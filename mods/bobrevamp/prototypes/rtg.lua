local startup = settings.startup
if not bobmods.plates or startup["bobmods-revamp-rtg"].value ~= true then return end

local powder = require("prototypes.powder")()
local icons = "__bobrevamp__/graphics/icons/"
local function item(name, amount) return {type = "item", name = name, amount = amount} end
local function fluid(name, amount, outlet)
  return {type = "fluid", name = name, amount = amount, fluidbox_index = outlet}
end
local function tint(r, g, b) return {r = r, g = g, b = b, a = 0} end
local function chemistry(id, time, ingredients, results, primary, secondary, tertiary, size)
  local name = "bob-" .. id
  return {
    type = "recipe", name = name, categories = {"chemistry"}, enabled = false,
    subgroup = size and "bob-resource-chemical" or "fluid-recipes", order = "f[" .. id .. "]",
    icon = size and icons .. id .. ".png", icon_size = size, energy_required = time,
    ingredients = ingredients, results = results,
    -- Chloride reprocessing has no same-named product and no main product.
    main_product = results[1].name == name and name or nil,
    crafting_machine_tint = {primary = primary, secondary = secondary, tertiary = tertiary},
  }
end

-- The RTG powders sort together, independently of their recipe orders.
data:extend({powder("sodium-carbonate", 32, 200, 500, "sodium-chlorate")})
if startup["bobmods-revamp-hardmode"].value == true then
  local function brine(name)
    return {
      type = "fluid", name = name, subgroup = "fluid", order = "a[fluid]-a[brine]",
      default_temperature = 15, max_temperature = 100, gas_temperature = 100, heat_capacity = "0.2kJ",
      base_color = {r = 0.5, g = 0.5, b = 0.8}, flow_color = {r = 1, g = 1, b = 1},
    }
  end
  local plain, ammoniated = brine("bob-brine"), brine("bob-ammoniated-brine")
  plain.icon, plain.icon_size = icons .. "brine.png", 32
  ammoniated.icons = {
    {icon = plain.icon, icon_size = plain.icon_size},
    {icon = icons .. "ammonia.png", icon_size = 64, scale = 0.25, shift = {0, 5}},
  }
  data:extend({
    plain, ammoniated,
    powder("sodium-bicarbonate", 32, 200, 500, "sodium-chlorate"),
    powder("ammonium-chloride", 64, 100, 1000, "sodium-chlorate"),
    chemistry("brine", 0.5,
      {item("bob-salt", 1), fluid("water", 10)}, {fluid("bob-brine", 10)},
      tint(0.5, 0.5, 1), tint(0.5, 0.5, 0.8), tint(0.4, 0.4, 0.8)),
    chemistry("ammoniated-brine", 1,
      {fluid("bob-brine", 10), fluid("ammonia", 25)}, {fluid("bob-ammoniated-brine", 10)},
      tint(0.5, 0.5, 1), tint(0.5, 0.5, 0.8), tint(0.4, 0.4, 0.8)),
    chemistry("sodium-bicarbonate", 1,
      {fluid("bob-ammoniated-brine", 10), fluid("bob-carbon-dioxide", 25)},
      {item("bob-sodium-bicarbonate", 1), item("bob-ammonium-chloride", 1)},
      tint(0.5, 0.5, 0.5), tint(0.7, 0.7, 0.7), tint(0.4, 0.4, 0.4), 32),
    chemistry("sodium-carbonate", 1, {item("bob-sodium-bicarbonate", 2)},
      {item("bob-sodium-carbonate", 1), fluid("water", 10, 1), fluid("bob-carbon-dioxide", 25, 2)},
      tint(0.5, 0.5, 0.5), tint(0, 0.5, 0.8), tint(0.8, 0.4, 0.4), 32),
    chemistry("ammonium-chloride-reprocessing", 2,
      {item("bob-ammonium-chloride", 2), item("bob-limestone", 1)},
      {item("bob-calcium-chloride", 1), fluid("ammonia", 50), fluid("water", 10)},
      tint(0.5, 0.5, 0.5), tint(0.5, 0.5, 1), tint(0, 0.5, 0.8), 64),
    {
      type = "recipe", name = "bob-brine-electrolysis", icon = icons .. "brine-electrolysis.png", icon_size = 64,
      subgroup = "bob-fluid-electrolysis", order = "b[fluid-chemistry]-b[brine-electrolysis]",
      categories = {"bob-electrolysis"}, enabled = false, energy_required = 1.5, allow_decomposition = false,
      ingredients = {fluid("bob-brine", 10)},
      results = {item("bob-sodium-hydroxide", 1), fluid("bob-chlorine", 25), fluid("bob-hydrogen", 10)},
    },
  })
else
  data:extend({
    chemistry("sodium-carbonate", 5, {item("bob-salt", 2), item("stone", 1)},
      {item("bob-sodium-carbonate", 1), item("bob-calcium-chloride", 1)},
      tint(0.5, 0.5, 0.5), tint(0.7, 0.7, 0.7), tint(0.4, 0.4, 0.4), 32),
  })
end

local rtg_icon = icons .. "technology/rtg.png"
data:extend({
  powder("sodium-cobaltate", 32, 200, 1000, "sodium-chlorate"),
  {
    type = "item", name = "bob-rtg", icon = rtg_icon, icon_size = 128,
    subgroup = "intermediate-product", order = "m[rtg]", stack_size = 50, weight = 20000,
    drop_sound = {filename = "__base__/sound/item/reactor-inventory-move.ogg", volume = 0.7},
    inventory_move_sound = {filename = "__base__/sound/item/reactor-inventory-move.ogg", volume = 0.7},
    pick_sound = {filename = "__base__/sound/item/reactor-inventory-pickup.ogg", volume = 0.6},
  },
  chemistry("sodium-cobaltate", 12, {item("bob-sodium-carbonate", 6), item("bob-cobalt-oxide", 5)},
    {item("bob-sodium-cobaltate", 5), fluid("bob-oxygen", 200)},
    tint(0.3, 0.5, 1), tint(0.7, 0.7, 0.7), tint(0.8, 0.4, 0.4), 32),
  {
    type = "recipe", name = "bob-rtg", categories = {"advanced-crafting"}, energy_required = 20, enabled = false,
    ingredients = {item("bob-plutonium-239", 1), item("bob-lead-plate", 1),
      item("bob-aluminium-plate", 5), item("bob-sodium-cobaltate", 2)},
    results = {item("bob-rtg", 1)},
  },
})

-- Hard mode normally owns the CO2 vent. The non-hard route does not
-- produce this fluid, but a separate provider can still supply it.
if bobmods.plates.make_void_fluid_recipe and data.raw.fluid["bob-carbon-dioxide"] and not data.raw.recipe["void-bob-carbon-dioxide"] then
  bobmods.plates.make_void_fluid_recipe("bob-carbon-dioxide", 25, 10)
end

data:extend({{
  type = "technology", name = "bob-rtg", icon = rtg_icon, icon_size = 128, order = "d-b-b6",
  prerequisites = {"bob-nitrogen-processing", "bob-cobalt-processing", "bob-aluminium-processing", "nuclear-fuel-reprocessing"},
  effects = {
    {type = "unlock-recipe", recipe = "bob-sodium-carbonate"},
    {type = "unlock-recipe", recipe = "bob-sodium-cobaltate"},
    {type = "unlock-recipe", recipe = "bob-rtg"},
  },
  unit = {count = 200, ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}}, time = 30},
}})
if not mods["bobclasses"] then
  bobmods.lib.tech.add_science_pack("bob-rtg", "production-science-pack", 1)
  bobmods.lib.tech.add_science_pack("bob-rtg", "utility-science-pack", 1)
  bobmods.lib.tech.add_prerequisite("bob-rtg", "utility-science-pack")
end
