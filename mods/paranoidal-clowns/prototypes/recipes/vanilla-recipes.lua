local AF = angelsmods.functions
local parts = require("prototypes.recipes.parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid

-- The processing pass observes the incoming lead trigger. AngelBob sets
-- lead.plate later, after this recipe and its consumers have been selected.
if angelsmods.trigger.smelting_products.lead.plate == true then
  data:extend({{
    type = "recipe", name = "copper-nickel-firearm-magazine", energy_required = 1, enabled = false,
    ingredients = {item("copper-plate", 3), item("angels-plate-lead", 2)},
    results = {item("firearm-magazine", 1)},
  }})
end

local function processed(metal, category, feed, additive)
  local group, product = "clowns-" .. metal, "clowns-processed-" .. metal
  return recipe(group .. "-ore-processing", category, group, 2, "a", {
    ingredients = {feed, additive}, results = {item(product, 2)},
    icons = AF.get_object_icons(product), localised_name = {"item-name." .. product},
  })
end

local function pellets(metal, category, additive)
  local group, product = "clowns-" .. metal, "clowns-pellet-" .. metal
  return recipe(group .. "-processed-processing", category, group, 2, "b", {
    ingredients = {item("clowns-processed-" .. metal, 3), additive}, results = {item(product, 4)},
    icons = AF.get_object_icons(product), localised_name = {"item-name." .. product},
  })
end

local function blast(metal, category, product, ingredients, byproduct)
  local group = "clowns-" .. metal
  return recipe(group .. "-pellet-smelting", category, group, 4, "d", {
    ingredients = ingredients, results = {item(product, 24), byproduct},
    icons = AF.get_object_icons(product), localised_name = {"item-name." .. product},
  })
end

local function powder_mix(variant, order, ...)
  local product = "clowns-casting-powder-depleted-uranium"
  local inputs = {item("clowns-powder-depleted-uranium", 12)}
  for i = 1, select("#", ...) do inputs[i + 1] = item(select(i, ...), 12) end
  local category = variant == 1 and "angels-powder-mixing-3" or "angels-powder-mixing-4"
  return recipe(product .. "-" .. variant, category, "clowns-depleted-uranium-casting", 4, order, {
    ingredients = inputs, results = {item(product, 12 * #inputs)},
    icons = AF.get_object_icons(product), localised_name = {"item-name." .. product},
  })
end

local function sinter(metal, order)
  local product = "clowns-plate-" .. metal
  return recipe(product, "angels-sintering-4", "clowns-" .. metal .. "-casting", 4, order, {
    ingredients = {item("clowns-casting-powder-" .. metal, 12)}, results = {item(product, 12)},
  })
end

local function salination(name, order, amount, salt)
  local product = "clowns-magnesium-ore"
  local ore = item(product, amount)
  return recipe(name, "angels-salination-plant", "angels-water-salination", 5, order, {
    ingredients = {fluid("angels-water-saline", 1000)},
    results = salt and {item("angels-solid-salt", 10), ore} or {ore},
    icons = AF.create_solid_recipe_icon(salt and {"angels-solid-salt"} or nil, product, {"angels-water-saline"}),
  })
end

local function uranium(product, order, feed, reagent)
  return recipe(product, "chemistry", "clowns-uranium", 5, order, {
    allow_decomposition = false, ingredients = {feed, fluid(reagent, 10)},
    results = {item(product, 12)}, icons = AF.get_object_icons(product),
  })
end

local function oxide(variant, category, order, feed)
  local product = "clowns-solid-uranium-oxide"
  return recipe(product .. "-" .. variant, category, "clowns-uranium", 10, order, {
    allow_decomposition = false, ingredients = {item(feed, 24), fluid("angels-gas-hydrogen", 40)},
    results = {item(product, 24)}, localised_name = {"item-name." .. product},
    icons = AF.add_number_icon_layer(AF.get_object_icons(product), variant, angelsmods.smelting.number_tint),
  })
end

data:extend({
  recipe("clowns-neurotoxin-capsule", "chemistry", nil, 4, "m", {
    ingredients = {
      fluid("clowns-liquid-dimethylmercury", 100), item("steel-plate", 2), item("plastic-bar", 5), item("processing-unit", 2),
    },
    results = {item("clowns-neurotoxin-capsule", 1)}, icons = AF.get_object_icons("clowns-neurotoxin-capsule"),
  }),

  processed("depleted-uranium", "angels-ore-processing-3", item("uranium-238", 16)),
  pellets("depleted-uranium", "angels-pellet-pressing-2"),
  blast("depleted-uranium", "angels-blast-smelting-4", "clowns-powder-depleted-uranium", {
    item("clowns-pellet-depleted-uranium", 8),
  }),
  powder_mix(1, "e-a"),
  powder_mix(2, "e-b", "clowns-powder-osmium"),
  powder_mix(3, "e-c", "angels-powder-aluminium"),
  powder_mix(4, "e-d", "clowns-powder-osmium", "angels-powder-aluminium"),
  sinter("depleted-uranium", "f"),

  processed("magnesium", "angels-ore-processing-3", item("clowns-magnesium-ore", 4)),
  pellets("magnesium", "angels-pellet-pressing-2"),
  blast("magnesium", "angels-blast-smelting-4", "clowns-ingot-magnesium", {
    item("clowns-pellet-magnesium", 8), item("angels-solid-coke", 2), item("angels-solid-limestone", 2),
    fluid("angels-liquid-hydrochloric-acid", 30),
  }, item("angels-solid-calcium-chloride", 2)),
  -- Remelting and the pack can require these before the Angel override flush.
  recipe("clowns-molten-magnesium-smelting", "angels-induction-smelting-4", "clowns-magnesium-casting", 4, "i", {
    ingredients = {item("clowns-ingot-magnesium", 12)}, results = {fluid("clowns-liquid-molten-magnesium", 120)},
    localised_name = {"fluid-name.clowns-liquid-molten-magnesium"},
  }),
  recipe("clowns-plate-magnesium", "angels-casting-4", "clowns-magnesium-casting", 4, "j", {
    ingredients = {fluid("clowns-liquid-molten-magnesium", 40)}, results = {item("clowns-plate-magnesium", 4)},
  }),

  recipe("clowns-thermal-filtering-mercury", "angels-water-treatment", "angels-water-treatment", 1, "h", {
    ingredients = {fluid("angels-thermal-water", 100)},
    results = {fluid("clowns-liquid-mercury", 40), fluid("angels-water-purified", 60)},
    icons = AF.create_liquid_recipe_icon({"angels-water-purified", "clowns-liquid-mercury"},
      {{238, 113, 22}, {203, 99, 15}, {167, 78, 13}}),
  }),
  recipe("clowns-dimethylmercury-synthesis", "chemistry", "angels-petrochem-chlorine", 10, "z", {
    ingredients = {fluid("clowns-liquid-mercury", 10), fluid("angels-gas-chlor-methane", 20), item("angels-solid-sodium", 2)},
    results = {fluid("clowns-liquid-dimethylmercury", 10), item("angels-solid-salt", 2)},
    icons = AF.create_viscous_liquid_recipe_icon({"angels-solid-salt"}, {{118, 141, 138}, {94, 113, 110}, {94, 113, 110}}),
  }),

  processed("osmium", "angels-ore-processing", item("clowns-osmium-ore", 4), item("angels-solid-sodium-carbonate", 6)),
  pellets("osmium", "angels-pellet-pressing", item("angels-solid-ammonium-perchlorate", 6)),
  blast("osmium", "angels-blast-smelting", "clowns-powder-osmium", {item("clowns-pellet-osmium", 8)},
    item("angels-solid-salt", 6)),
  recipe("clowns-casting-powder-osmium", "angels-powder-mixing", "clowns-osmium-casting", 4, "a", {
    ingredients = {item("clowns-powder-osmium", 8), item("angels-solid-sodium-hydroxide", 8)},
    results = {item("clowns-casting-powder-osmium", 16)}, icons = AF.get_object_icons("clowns-casting-powder-osmium"),
  }),
  sinter("osmium", "b"),

  recipe("crushed-stone-sorting", "angels-ore-sorting", "angels-ore-sorting-t1", 1, "i", {
    allow_decomposition = false, ingredients = {item("angels-stone-crushed", 20)},
    results = {item("angels-slag", 7), item("clowns-phosphorus-ore", 1)},
    icons = {
      {icon = "__angelsrefininggraphics__/graphics/icons/sort-icon.png", icon_size = 32},
      {icon = "__angelsrefininggraphics__/graphics/icons/stone-crushed.png", icon_size = 32, scale = 0.5, shift = {8, 8}},
    },
  }),
  recipe("clowns-white-phosphorus-smelting", "angels-chemical-smelting", "clowns-phosphorus", 10, "a", {
    allow_decomposition = false,
    ingredients = {item("clowns-phosphorus-ore", 24), item("angels-solid-sand", 2), item("angels-solid-carbon", 2)},
    results = {item("clowns-solid-white-phosphorus", 24), fluid("angels-gas-carbon-monoxide", 10)},
    icons = AF.get_object_icons("clowns-solid-white-phosphorus"),
  }),
  recipe("clowns-phosphoric-acid-1", "chemistry", "clowns-phosphorus", 10, "b", {
    allow_decomposition = false, ingredients = {item("clowns-phosphorus-ore", 8), fluid("sulfuric-acid", 10)},
    results = {fluid("clowns-liquid-phosphoric-acid", 10), item("angels-solid-calcium-sulfate", 1)},
    icons = AF.create_liquid_recipe_icon({"clowns-liquid-phosphoric-acid"}, {{r = 244, g = 125, b = 1}, {242, 242, 242}, {214, 12, 12}}),
  }),
  recipe("clowns-white-phosphorus-smelting-2", "angels-chemical-smelting-2", "clowns-phosphorus", 10, "a", {
    allow_decomposition = false,
    ingredients = {item("clowns-solid-white-phosphorus", 24), fluid("clowns-liquid-phosphoric-acid", 10)},
    results = {{type = "fluid", name = "clowns-liquid-phosphoric-acid", amount = 60, ignored_by_productivity = 30}},
    icons = AF.create_solid_recipe_icon(nil, "clowns-liquid-phosphoric-acid", {"clowns-solid-white-phosphorus"}),
  }),

  salination("intermediate-salination", "f", 5, true),
  salination("advanced-salination", "g", 10, false),

  -- This is the early subgroup; data-updates moves it after Nuclear processing.
  recipe("advanced-uranium-processing", "centrifuging", "raw-material", 5, "k-a", {
    ingredients = {item("clowns-solid-uranium-hexafluoride", 8)},
    results = {
      {type = "item", name = "uranium-235", independent_probability = 0.007, amount = 1},
      {type = "item", name = "uranium-238", independent_probability = 0.993, amount = 1},
    },
    icons = {{icon = "__paranoidal-clowns__/graphics/icons/advanced-uranium-processing.png", icon_size = 32}},
  }),
  uranium("clowns-solid-uranium-hexafluoride", "f", item("clowns-solid-uranium-tetrafluoride", 12), "clowns-gas-fluorine"),
  uranium("clowns-solid-uranium-tetrafluoride", "e", item("clowns-solid-uranium-oxide", 12), "angels-liquid-hydrofluoric-acid"),
  oxide(1, "angels-chemical-smelting-3", "c", "uranium-ore"),
  oxide(2, "angels-chemical-smelting-4", "d", "clowns-solid-ammonium-diuranate"),
  uranium("clowns-solid-ammonium-diuranate", "b", item("clowns-solid-uranyl-nitrate", 12), "angels-gas-ammonia"),
  uranium("clowns-solid-uranyl-nitrate", "a", item("uranium-ore", 10), "angels-liquid-nitric-acid"),

  recipe("clowns-osmium-rounds-magazine", "advanced-crafting", "ammo", 10, "a[basic-clips]-d[osmium-rounds-magazine]", {
    allow_decomposition = false,
    ingredients = {item("piercing-rounds-magazine", 1), item("clowns-plate-osmium", 1)},
    results = {item("clowns-osmium-rounds-magazine", 1)}, icons = AF.get_object_icons("clowns-osmium-rounds-magazine"),
  }),
})
