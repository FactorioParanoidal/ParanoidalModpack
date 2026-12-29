local AF = angelsmods.functions
local parts = require("prototypes.recipe-parts")
local recipe, item, fluid = parts.recipe, parts.item, parts.fluid
local icons = "__paranoidal-petrochem__/graphics/icons/"
local phosgene = "__angelspetrochemgraphics__/graphics/icons/molecules/phosgene.png"

-- Keep the output order, including the two different nitrous oxide routes.
-- The carrier count is the number of catalysts consumed, not the fluid yield.
data:extend({
  recipe("liquid-plastic-pvc", "solids", 2, {
    ingredients = {fluid("angels-liquid-naphtha", 5), fluid("gas-vinyl-chloride", 30)},
    results = {fluid("angels-liquid-plastic", 20)},
    order = "a[plastic]-a[liquid]-bz",
    icons = parts.numbered_solid("solid-polyvinyl-chloride", 32, 2, 32), icon_size = 32,
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-plastic"),
  }),
  recipe("pmma-synthesis", "solids", 1, {
    ingredients = {fluid("liquid-methyl-methacrylate", 20)},
    results = {item("solid-pmma", 1)},
    icon = icons .. "solid-polymethyl-methacrylate.png", icon_size = 32,
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-methyl-methacrylate"),
    order = "i[pmma-synthesis]",
  }),
  recipe("acrylonitrile-synthesis", "nitrogen", 2, {
    ingredients = {
      fluid("angels-gas-propene", 100), fluid("angels-gas-ammonia", 100), item("catalyst-metal-cyan", 1),
    },
    results = {fluid("liquid-acrylonitrile", 100), parts.carrier(1)},
    icons = parts.liquid("acrylonitrile", "CNH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-acrylonitrile"),
    order = "j[acryllonitrile-synthesis]",
  }),
  recipe("vinyl-chloride-synthesis", "chlorine", 2, {
    ingredients = {
      fluid("angels-gas-ethylene", 150), fluid("angels-gas-chlorine", 75),
      item("angels-catalyst-metal-red", 1), item("angels-catalyst-metal-blue", 1),
    },
    results = {fluid("gas-vinyl-chloride", 75), parts.carrier(2)},
    icons = parts.gas("vinyl-chloride", "CClH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-vinyl-chloride"),
    order = "j",
  }),
  recipe("acetone-cyanohydrin-synthesis", "nitrogen", 2, {
    ingredients = {fluid("angels-gas-acetone", 50), fluid("gas-hydrogen-cyanide", 50)},
    results = {fluid("liquid-acetone-cyanohydrin", 100)},
    icons = parts.liquid("acetone-cyanohydrin", "CON"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-acetone-cyanohydrin"),
    order = "m[acetone-cyanohydrin-synthesis]",
  }),
  recipe("methyl-methacrylate-synthesis", "chemistry", 2, {
    categories = {"angels-advanced-chemistry"},
    ingredients = {
      fluid("liquid-acetone-cyanohydrin", 50), fluid("angels-gas-methanol", 100),
      fluid("angels-liquid-sulfuric-acid", 50),
    },
    results = {fluid("liquid-methyl-methacrylate", 50), item("solid-ammonium-sulphate", 5)},
    icons = parts.liquid("methyl-methacrylate", "CHO"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("liquid-methyl-methacrylate"),
    order = "f",
  }),
  recipe("phosgene-synthesis", "chlorine", 2, {
    ingredients = {fluid("angels-gas-carbon-monoxide", 50), fluid("angels-gas-chlorine", 50)},
    results = {fluid("gas-phosgene", 100)},
    icons = AF.create_gas_recipe_icon({{phosgene, 72}}, "CClO"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-phosgene"),
    order = "k[phosgene-synthesis]",
  }),
  recipe("nitrous-oxide-synthesis-1", "nitrogen", 2, {
    categories = {"angels-advanced-chemistry"},
    ingredients = {
      fluid("angels-gas-urea", 50), fluid("angels-liquid-nitric-acid", 20), fluid("angels-liquid-sulfuric-acid", 30),
    },
    results = {item("solid-ammonium-sulphate", 4), fluid("gas-nitrous-oxide", 60)},
    icons = parts.gas("nitrous-oxide", "NNO", "solid-ammonium-sulphate"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-nitrous-oxide"),
    order = "k[nitrous-oxide-synthesis-1]",
  }),
  recipe("nitrous-oxide-synthesis-2", "nitrogen", 2, {
    ingredients = {item("solid-ammonium-sulphate", 5), item("angels-solid-sodium-nitrate", 5)},
    results = {fluid("gas-nitrous-oxide", 100)},
    icons = parts.gas("nitrous-oxide", "NNO"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-nitrous-oxide"),
    order = "l[nitrous-oxide-synthesis-2]",
  }),
  recipe("sodium-nitrate-synthesis", "basics", 2, {
    categories = {"angels-liquifying"},
    ingredients = {item("angels-solid-sodium-hydroxide", 5), fluid("angels-liquid-nitric-acid", 50)},
    results = {item("angels-solid-sodium-nitrate", 10)},
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-nitric-acid"),
    order = "i[sodium-nitrate-synthesis]",
  }),
  recipe("hydrogen-cyanide-synthesis", "nitrogen", 1, {
    categories = {"angels-advanced-chemistry"},
    ingredients = {
      fluid("angels-gas-methane", 20), fluid("angels-gas-ammonia", 20), fluid("angels-gas-oxygen", 30),
      item("angels-catalyst-metal-green", 1),
    },
    results = {fluid("gas-hydrogen-cyanide", 20), parts.carrier(1)},
    icons = parts.gas("hydrogen-cyanide", "CNH"),
    crafting_machine_tint = AF.get_fluid_recipe_tint("gas-hydrogen-cyanide"),
    order = "l",
  }),
  recipe("liquid-plastic-pmma", "solids", 2, {
    ingredients = {item("solid-pmma", 1)},
    results = {fluid("angels-liquid-plastic", 30)},
    order = "a[plastic]-a[liquid]-cz",
    icons = parts.numbered_solid("solid-polymethyl-methacrylate", 32, 3, 32), icon_size = 32,
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-plastic"),
  }),
  -- The complete ore pair is chosen in data-updates, not at registration.
  recipe("catalyst-metal-cyan", "catalysts", 2, {
    categories = {"crafting"},
    ingredients = {item("iron-plate", 1), item("copper-plate", 1)},
    results = {item("catalyst-metal-cyan", 10)},
    icon = icons .. "catalyst-metal-cyan.png", icon_size = 32,
    order = "e[catalyst-metal-cyan]",
  }),
  recipe("liquid-fuel-oil-catalyst", "carbon-oil-feed", 6, {
    categories = {"angels-advanced-chemistry"},
    ingredients = {
      fluid("gas-nitrous-oxide", 20), fluid("angels-liquid-cupric-chloride-solution", 30),
      fluid("angels-gas-synthesis", 90), item("angels-catalyst-metal-blue", 1),
    },
    results = {fluid("angels-liquid-fuel-oil", 80), parts.carrier(1)},
    icons = AF.create_liquid_recipe_icon({"angels-liquid-fuel-oil"}, {
      {r = 233 / 255, g = 254 / 255, b = 127 / 255}, {r = 233 / 255, g = 254 / 255, b = 127 / 255},
      {r = 255, g = 105, b = 180},
    }),
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-fuel-oil"), order = "f",
  }),
  recipe("gas-phosgene", "chlorine-2", 2, {
    ingredients = {
      item("angels-solid-carbon", 1), fluid("angels-gas-carbon-monoxide", 60), fluid("angels-gas-chlorine", 40),
    },
    results = {fluid("gas-phosgene", 100)},
    icons = AF.create_gas_recipe_icon({{phosgene, 72}}, "CClC"),
    crafting_machine_tint = AF.get_recipe_tints({
      "gas-phosgene", "angels-gas-carbon-monoxide", "angels-gas-chlorine", AF.fluid_color("Cb"),
    }),
    order = "l",
  }),
  recipe("pc-synthesis", "solids", 1, {
    ingredients = {fluid("angels-liquid-bisphenol-a", 10), fluid("gas-phosgene", 10)},
    results = {item("solid-pc", 1)},
    icon = icons .. "solid-polycarbonate.png", icon_size = 32,
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-plastic"),
    order = "j[pc-synthesis]",
  }),
  recipe("liquid-plastic-pc", "solids", 2, {
    ingredients = {item("solid-pc", 1)},
    results = {fluid("angels-liquid-plastic", 20)},
    order = "a[plastic]-a[liquid]-az",
    icons = parts.numbered_fluid("angels-liquid-plastic", 1),
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-plastic"),
  }),
  recipe("liquid-plastic-abs", "solids", 3, {
    categories = {"angels-advanced-chemistry"},
    ingredients = {
      fluid("angels-gas-butadiene", 20), fluid("angels-liquid-styrene", 50), fluid("liquid-acrylonitrile", 30),
    },
    results = {fluid("angels-liquid-plastic", 100)},
    icons = parts.numbered_solid("solid-acrylonitrile-butadiene-styrene", 32, 4, 32), icon_size = 32,
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-plastic"),
    order = "a[plastic]-a[liquid]-da",
  }),
})

data:extend({
  recipe("PF-resin", "solids", 3, {
    ingredients = {fluid("angels-gas-formaldehyde", 20), fluid("angels-liquid-phenol", 20)},
    results = {fluid("angels-liquid-resin", 40)},
    icons = parts.numbered_fluid("angels-liquid-resin", 4),
    order = "b[resin]-a[liquid]-d",
    crafting_machine_tint = AF.get_fluid_recipe_tint("angels-liquid-resin"),
  }),
})
