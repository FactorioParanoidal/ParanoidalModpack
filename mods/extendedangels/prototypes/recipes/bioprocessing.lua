if not angelsmods.bioprocessing then return end

local bio = require("prototypes.bio-families")
local recipes = {}
local function item(name, amount)
  return { type = "item", name = name, amount = amount }
end

-- The building tier is not the material tier. Keep the previous machine
-- first and any biome-specific cost second, before the RB substitutions.
local function upgrade(family, tier, material, cost, extra)
  local name, prefix = family[tier], "t" .. material .. "-"
  local inputs = { item(family[tier - 1], 1) }
  if extra then inputs[2] = item(extra, 1) end
  inputs[#inputs + 1] = item(prefix .. "plate", cost.plate)
  inputs[#inputs + 1] = item(prefix .. "circuit", cost.circuit)
  inputs[#inputs + 1] = item(prefix .. "brick", cost.brick)
  if cost.pipe then inputs[#inputs + 1] = item(prefix .. "pipe", cost.pipe) end
  if cost.gears then inputs[#inputs + 1] = item(prefix .. "gears", cost.gears) end
  recipes[#recipes + 1] = {
    type = "recipe", name = name, energy_required = 5, enabled = false,
    ingredients = inputs, results = { item(name, 1) },
  }
end

local function pair(family, material, cost, extra)
  upgrade(family, 2, material, cost, extra)
  upgrade(family, 3, material + 1, cost, extra)
end

upgrade(bio.algae, 5, 4, { plate = 11, circuit = 4, brick = 11, pipe = 18 })

-- The tree buildings are registered by tier, the remaining ones by family.
local generator = { plate = 2, circuit = 2, brick = 1, pipe = 3 }
local arboretum = { plate = 6, circuit = 2, brick = 6, pipe = 8 }
for tier = 2, 3 do
  upgrade(bio.temperate_generator, tier, tier, generator, "angels-temperate-tree")
  upgrade(bio.swamp_generator, tier, tier, generator, "angels-swamp-tree")
  upgrade(bio.desert_generator, tier, tier, generator, "angels-desert-tree")
  upgrade(bio.arboretum, tier, tier, arboretum)
end

pair(bio.press, 3, { plate = 2, circuit = 2, brick = 1, pipe = 1, gears = 2 })
pair(bio.processor, 2, { plate = 5, circuit = 8, brick = 5, gears = 4 })
pair(bio.butchery, 3, { plate = 3, circuit = 1, brick = 2, gears = 2 })
pair(bio.composter, 2, { plate = 2, circuit = 2, brick = 2, gears = 2 })

local farm = { plate = 8, circuit = 2, brick = 9, pipe = 3 }
pair(bio.crop, 2, farm)
pair(bio.temperate, 4, farm, "angels-temperate-upgrade")
pair(bio.desert, 4, farm, "angels-desert-upgrade")
pair(bio.swamp, 4, farm, "angels-swamp-upgrade")

pair(bio.hatchery, 4, { plate = 2, circuit = 4, brick = 2 })
pair(bio.nutrient, 3, { plate = 1, circuit = 2, brick = 1, pipe = 2, gears = 2 })
pair(bio.fish, 3, { plate = 2, circuit = 5, brick = 4, pipe = 25 })
pair(bio.puffer, 4, { plate = 4, circuit = 4, brick = 3, pipe = 11 })
pair(bio.biter, 5, { plate = 10, circuit = 4, brick = 19, pipe = 11 })
pair(bio.seed, 2, { plate = 1, circuit = 4, brick = 1, gears = 2 })

angelsmods.functions.RB.build(recipes)
