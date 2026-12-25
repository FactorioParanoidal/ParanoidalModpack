-- A first culture is made from compost and raw broth. The faster route
-- recirculates ten seeds and consumes part of the resulting lactic acid.
if data.raw.item["angels-temperate-garden"] then
  data:extend(
    {
      {
        type = "item",
        name = "bacterial-growth-seed",
        icon = "__paranoidal-petrochem__/graphics/icons/bacterial-mother-2.png",
        icon_size = 64,
        subgroup = "angels-bio-processor-fermentation",
        order = "a[bacterial-growth-seed]",
        stack_size = 20
      },
      {
        type = "recipe",
        name = "Bacterial-Anerobic-Fermentation",
        categories = {"chemistry"},
        subgroup = "angels-bio-processor-fermentation",
        enabled = false,
        energy_required = 4,
        ingredients = {
          { type = "fluid", name = "angels-liquid-fermentation-raw", amount = 100 },
          { type = "item", name = "bacterial-growth-seed", amount = 1 },
        },
        results =
        {
          { type = "fluid", name = "liquid-lactic-acid", amount = 200 },
          { type = "item", name = "angels-solid-compost",   amount = 1 },
        },
        order = "h",
        icons = angelsmods.functions.create_liquid_recipe_icon({ "liquid-lactic-acid" }, "COH"), --generate_fluid_recipe_icons("lactic_acid","coh","liq"),
        crafting_machine_tint = angelsmods.functions.get_fluid_recipe_tint("liquid-lactic-acid"),
      },
      {
        type = "recipe",
        name = "lactic-acid-esterification",
        categories = {"chemistry"},
        subgroup = "angels-bio-plastic",
        enabled = false,
        energy_required = 3,
        ingredients = {
          { type = "fluid", name = "liquid-lactic-acid", amount = 200 },
          { type = "fluid", name = "angels-gas-sulfur-dioxide", amount = 100 },
        },
        results = {
          { type = "fluid", name = "angels-liquid-plastic",          amount = 50 },
          { type = "fluid", name = "angels-liquid-sulfuric-acid", amount = 100 },
        },
        order = "g",
        icons = {
          {
            icon = "__paranoidal-petrochem__/graphics/icons/poly-lactic-acid-plastic.png",
          },
        },
        crafting_machine_tint = angelsmods.functions.get_fluid_recipe_tint("angels-liquid-plastic"),
        icon_size = 32,
      },
      {
        type = "recipe",
        name = "bacterial-growth-seed-cultivation",
        categories = {"chemistry"},
        subgroup = "angels-bio-processor-fermentation",
        enabled = false,
        energy_required = 100,
        ingredients = {
          { type = "fluid", name = "angels-liquid-fermentation-raw", amount = 5000 },
          { type = "item", name = "angels-solid-compost",        amount = 5 },
        },
        results = {
          { type = "item", name = "bacterial-growth-seed", amount = 1 },
        },
        order = "c",
        icons = {
          {
            icon = "__paranoidal-petrochem__/graphics/icons/bacterial-mother-1.png",
            icon_size = 64,
          },
        },
        crafting_machine_tint = angelsmods.functions.get_fluid_recipe_tint("angels-liquid-fermentation-raw"),
        icon_size = 32,
      },
      {
        type = "recipe",
        name = "bacterial-growth-seed-cultivation-2",
        categories = {"chemistry"},
        subgroup = "angels-bio-processor-fermentation",
        enabled = false,
        energy_required = 20,
        ingredients = {
          { type = "fluid", name = "angels-liquid-fermentation-raw", amount = 100 },
          { type = "fluid", name = "angels-liquid-sulfuric-acid", amount = 300 },
          { type = "fluid", name = "liquid-lactic-acid", amount = 80 },
          { type = "item", name = "bacterial-growth-seed", amount = 10, ignored_by_stats = 10 },
        },
        results = {
          { type = "item", name = "bacterial-growth-seed", amount = 12,
            ignored_by_stats = 10, ignored_by_productivity = 10 },
        },
        order = "c",
        icons = {
          {
            icon = "__paranoidal-petrochem__/graphics/icons/bacterial-mother-2.png",
            icon_size = 64,
          },
        },
        crafting_machine_tint = angelsmods.functions.get_fluid_recipe_tint("liquid-lactic-acid"),
        icon_size = 32,
      },
      {
        type = "technology",
        name = "bioplastic-pla",
        icon = "__angelsbioprocessinggraphics__/graphics/technology/press-tech.png",
        icon_size = 128,
        prerequisites =
        {
          "angels-bio-plastic-2",
        },
        effects =
        {
          {
            type = "unlock-recipe",
            recipe = "lactic-acid-esterification"
          },
          {
            type = "unlock-recipe",
            recipe = "Bacterial-Anerobic-Fermentation"
          },
          {
            type = "unlock-recipe",
            recipe = "bacterial-growth-seed-cultivation-2"
          },
          {
            type = "unlock-recipe",
            recipe = "bacterial-growth-seed-cultivation"
          },
        },
        unit =
        {
          count = 75,
          ingredients = {
            { "automation-science-pack", 1 },
            { "logistic-science-pack",   1 },
            { "chemical-science-pack",   1 },
            --{"alien-science-pack", 1}
          },
          time = 30
        },
      },
    })
end
