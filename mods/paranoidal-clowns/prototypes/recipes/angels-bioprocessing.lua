if not mods["angelsbioprocessing"] then return end
local parts = require("prototypes.recipes.parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid
local icons = "__angelsbioprocessinggraphics__/graphics/icons/"

local function garden(climate, route, category, seconds, order, ingredients)
  local name = climate .. "-garden"
  local product = "angels-" .. name
  return recipe(name .. "-" .. route, category, "angels-farming-" .. climate .. "-seed", seconds, order, {
    ingredients = ingredients, results = {item(product, 1)},
    main_product = route == "generation" and product or nil,
    icon = icons .. name .. ".png", icon_size = 32,
  })
end

local function generate(climate, seconds, soil, water, fertilizer)
  return garden(climate, "generation", "angels-" .. climate .. "-farming", seconds, "g[temperate-garden-generation]-c", {
    soil, fluid(water, 1000), item("angels-solid-fertilizer", fertilizer),
  })
end

local function mutate(climate, first, second)
  return garden(climate, "mutation", "angels-seed-extractor", 600, "mc", {
    item("angels-" .. first .. "-garden", 1), item("angels-" .. second .. "-garden", 1), item("uranium-235", 1),
  })
end

-- Registration and unlock order differ. Garden generation belongs to the
-- farming pass, mutation to its own technology; only generation names a main product.
data:extend({
  recipe("clowns-algae-violet", "angels-bio-processing-4", "bio-processing-violet", 20, "b", {
    ingredients = {fluid("angels-water-mineralized", 100), fluid("angels-gas-carbon-dioxide", 100)},
    results = {item("clowns-algae-violet", 40)},
  }),
  recipe("clowns-methylmercury-algae", "angels-liquifying", "bio-processing-violet", 3, "c [cellulose-fiber-algae]", {
    ingredients = {item("clowns-algae-violet", 10)}, results = {fluid("clowns-liquid-dimethylmercury", 2)},
    icons = angelsmods.functions.create_viscous_liquid_recipe_icon(nil,
      {{118, 141, 138}, {94, 113, 110}, {94, 113, 110}}, {"clowns-algae-violet"}),
  }),
  generate("swamp", 600, item("angels-solid-soil", 1000), "angels-water-viscous-mud", 200),
  generate("temperate", 1000, item("angels-solid-compost", 500), "water", 500),
  generate("desert", 1000, item("angels-solid-sand", 500), "angels-water-saline", 500),
  mutate("temperate", "desert", "swamp"),
  mutate("desert", "temperate", "swamp"),
  mutate("swamp", "desert", "temperate"),
  recipe("clowns-diammonium-phosphate-fertilizer", "chemistry", "clowns-phosphorus", 10, "c", {
    allow_decomposition = false,
    ingredients = {fluid("clowns-liquid-phosphoric-acid", 10), fluid("angels-gas-ammonia", 10)},
    results = {item("angels-solid-fertilizer", 1)},
    icons = {
      {icon = icons .. "solid-fertilizer.png", icon_size = 32, icon_mipmaps = 1},
      {icon = "__paranoidal-clowns__/graphics/icons/advsorting-overlay.png", icon_size = 32, icon_mipmaps = 1},
    },
  }),
})
