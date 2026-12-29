local AF = angelsmods.functions
local parts = require("prototypes.recipe-parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid
local icons = "__paranoidal-petrochem__/graphics/icons/"

-- Keep both early Bob bills independent. Later Angel and pack passes may
-- hide them, substitute the resin, or restore a different rubber recipe.
local function replace_bill(name, ingredient)
  local target = data.raw.recipe[name]
  if target and type(target.ingredients) == "table" then target.ingredients = {item(ingredient, 5)} end
end
replace_bill("bob-rubber", "bob-resin")
replace_bill("bob-resin-wood", "wood")

-- Chloroprene routes via butadiene and acetylene. These share the cracker
-- balance, but not the catalyst, molecule source or research unlock.
local function cracking(name, feed, catalyst, product, layers)
  return recipe(name, "cracking", 4, {
    categories = {"angels-steam-cracking"},
    ingredients = {fluid(feed, 60), fluid("steam", 120), item(catalyst, 1)},
    results = {fluid(product, 70), fluid("angels-gas-residual", 10), parts.carrier(1)},
    icons = layers, crafting_machine_tint = AF.get_fluid_recipe_tint(product), order = "d[" .. name .. "]",
  })
end

data:extend({
  cracking("catalyst-steam-cracking-butane-2", "angels-gas-butane", "angels-catalyst-metal-green",
    "angels-gas-butadiene", AF.create_gas_recipe_icon({
      {"__angelspetrochemgraphics__/graphics/icons/molecules/butadiene.png", 72},
    }, "CHSg")),
  recipe("butadiene-chlorination", "chlorine-2", 4, {
    ingredients = {fluid("angels-gas-butadiene", 60), fluid("angels-gas-chlorine", 60)},
    results = {fluid("liquid-dichlorobutene", 120)},
    icons = parts.liquid("dichlorobutene", "CClH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-dichlorobutene"),
    order = "d[butadiene-chlorination]",
  }),
  recipe("dichlorobutene-dechlorination", "chlorine-2", 4, {
    ingredients = {fluid("liquid-dichlorobutene", 100), item("angels-solid-sodium-hydroxide", 1)},
    results = {fluid("liquid-chlorobutadiene", 100), fluid("angels-water-saline", 100)},
    icons = parts.liquid("chloroprene", "CClH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-chlorobutadiene"),
    order = "d[dichlorbutene-dechlorination]",
  }),
  recipe("liquid-rubber-2", "solids-2", 2, {
    ingredients = {fluid("liquid-chlorobutadiene", 100)},
    results = {fluid("angels-liquid-rubber", 100)},
    icons = parts.numbered_fluid("angels-liquid-rubber", 2),
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-rubber"),
    order = "b[rubber]-a[liquid]-a",
  }),
})

data:extend({
  cracking("catalyst-steam-cracking-acetylene", "angels-gas-ethylene", "angels-catalyst-metal-red",
    "gas-acetylene", parts.gas("acetylene", "CHSg")),
  recipe("acetylene-diomerisation", "chemistry", 4, {
    ingredients = {fluid("gas-acetylene", 60)},
    results = {fluid("gas-vinyl-acetylene", 30)},
    icons = parts.gas("vinyl-acetylene", "CCH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-vinyl-acetylene"),
    order = "d[acetylene-diomerisation]",
  }),
  recipe("vinyl-acetlyene-chlorination", "chlorine-2", 4, {
    ingredients = {fluid("gas-vinyl-acetylene", 30), fluid("angels-gas-hydrogen-chloride", 40)},
    results = {fluid("liquid-chlorobutadiene", 50)},
    icons = parts.liquid("chloroprene", "CClH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-chlorobutadiene"),
    order = "d[vinyl-acetlyene-chlorination]",
  }),
})

local function unlock(name) return {type = "unlock-recipe", recipe = name} end

-- The roll and machine categories, saw return and productivity are adjusted
-- by data.lua after this batch. The technology has its own effect order.
data:extend({
  recipe("rubber-additive-1", "solids", 0.5, {
    ingredients = {item("angels-solid-carbon", 5)},
    results = {item("solid-rubber-additive", 2)},
    icons = parts.numbered_solid("solid-rubber-additive", 64, 1, 32),
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-rubber"), order = "f[rubber-additive]",
  }),
  recipe("rubber-additive-2", "solids", 0.5, {
    ingredients = {item("angels-solid-carbon", 2), item("solid-rubber-waste", 4)},
    results = {item("solid-rubber-additive", 3)},
    icons = parts.numbered_solid("solid-rubber-additive", 64, 2, 32), order = "f[rubber-additive]",
  }),
  recipe("angels-roll-rubber-converting", "solids", 0.5, {
    categories = {"crafting"},
    ingredients = {item("angels-roll-rubber", 1)}, results = {item("angels-solid-rubber", 4)},
    icons = {
      {icon = "__angelspetrochemgraphics__/graphics/icons/solid-rubber.png", icon_size = 32},
      {icon = icons .. "roll-blank.png", tint = {r = 0.1, g = 0.1, b = 0.1}, scale = 0.4375, shift = {-10, -10}},
    },
    icon_size = 32, order = "yb",
  }),
  recipe("angels-roll-rubber-casting", "solids", 0.5, {
    categories = {"advanced-crafting"},
    ingredients = {item("solid-rubber-vulcanised", 4), fluid("water", 100)},
    results = {item("angels-roll-rubber", 1)}, order = "ya",
  }),
  recipe("vulcanised-rubber-reforming", "feedstock", 0.5, {
    categories = {"angels-steam-cracking"},
    ingredients = {item("solid-rubber-powder", 72), fluid("angels-gas-compressed-air", 100)},
    results = {item("solid-rubber-vulcanised", 6)}, order = "ya",
  }),
  recipe("rubber-powderisation", "solids", 1, {
    categories = {"crafting"},
    ingredients = {item("solid-rubber-pellet", 32)}, results = {item("solid-rubber-powder", 48)}, order = "ya",
  }),
  recipe("rubber-pelletisation", "solids", 0.25, {
    categories = {"crafting"},
    ingredients = {item("solid-rubber-slab", 6)},
    results = {item("solid-rubber-pellet", 24), item("solid-rubber-waste", 1)},
    icons = {{icon = icons .. "solid-rubber-pellet.png", icon_size = 64}}, order = "ya",
  }),
  recipe("rubber-slabbing", "solids", 0.5, {
    categories = {"crafting"},
    ingredients = {item("solid-rubber-block", 11)}, results = {item("solid-rubber-slab", 33)},
    icons = {{icon = icons .. "solid-rubber-slab.png", icon_size = 64}}, order = "ya",
  }),
  recipe("rubber-block-molding", "solids", 1, {
    ingredients = {fluid("liquid-rubber-pre", 45), fluid("water", 160)},
    results = {item("solid-rubber-block", 5)},
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-rubber-pre"), order = "ya",
  }),
  recipe("rubber-masterbatching", "solids", 1, {
    ingredients = {fluid("angels-liquid-rubber", 25), item("solid-rubber-additive", 2)},
    results = {fluid("liquid-rubber-masterbatch", 35)},
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-rubber-masterbatch"), order = "ya",
  }),
  recipe("pre-rubber-mixing", "solids", 1, {
    ingredients = {fluid("liquid-rubber-masterbatch", 70), item("sulfur", 4)},
    results = {fluid("liquid-rubber-pre", 90)},
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-rubber-pre"), order = "ya",
  }),
  {
    type = "technology", name = "rubber-processing",
    icon = "__angelspetrochemgraphics__/graphics/technology/separator-tech.png", icon_size = 128,
    prerequisites = {"angels-rubber", angelsmods.bioprocessing and "angels-bio-arboretum-1" or nil},
    effects = {
      unlock("rubber-block-molding"), unlock("rubber-masterbatching"), unlock("pre-rubber-mixing"),
      unlock("rubber-slabbing"), unlock("rubber-powderisation"), unlock("vulcanised-rubber-reforming"),
      unlock("angels-roll-rubber-casting"), unlock("rubber-additive-2"), unlock("rubber-additive-1"),
      unlock("angels-roll-rubber-converting"), unlock("rubber-pelletisation"),
    },
    unit = {
      count = 75, time = 30,
      ingredients = {{"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1}},
    },
  },
})
