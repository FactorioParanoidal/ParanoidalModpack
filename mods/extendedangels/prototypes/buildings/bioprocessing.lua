if not angelsmods.bioprocessing then return end

local bio = require("prototypes.bio-families")
local tint = angelsmods.bioprocessing.number_tint
local icons = "__angelsbioprocessinggraphics__/graphics/icons/"
local groups = "angels-bio-processing-buildings-"
local nauvis, crops, processing, alien = "nauvis-a", "vegetabilis-a", "vegetabilis-b", "alien-a"

local function machine(order, speed, pollution, power)
  return { order = order, crafting_speed = speed, emissions_per_minute = pollution, energy_usage = power }
end

-- Both extensions inherit the same source, not each other. Publish each pair
-- of item and entity before registering its productivity exception.
local function extend(family, tier, spec, icon, subgroup, productive)
  spec.type, spec.source = family.type, family[family.donor]
  spec.tier, spec.next_upgrade = tier, family[tier + 1]
  spec.icon, spec.subgroup = icon, subgroup
  spec.allow_bio_productivity = productive
  extangels.extend_building(family[tier], spec, tint)
end

local function pair(family, file, group, second, third, productive)
  local icon, subgroup = icons .. file .. ".png", groups .. group
  extend(family, 2, second, icon, subgroup, productive)
  extend(family, 3, third, icon, subgroup, productive)
end

extend(bio.algae, 5, machine("a[algae]-e", 3, -100 / 3 * 3, "225kW"), icons .. "algae-farm.png", groups .. nauvis, true)
pair(bio.arboretum, "bio-arboretum", nauvis,
  machine("c[arboretum]-ab", 1, -200, "200kW"), machine("c[arboretum]-ac", 2, -400, "400kW"), true)

-- Seed generators deliberately do not share the arboretum's exemption.
local function generator(family, climate, order)
  pair(family, "bio-" .. climate .. "-generator", nauvis,
    machine(order .. "a", 1, -150, "200kW"), machine(order .. "b", 2, -300, "400kW"))
end
generator(bio.temperate_generator, "temperate", "b[generator]-a")
generator(bio.swamp_generator, "swamp", "b[generator]-b")
generator(bio.desert_generator, "desert", "b[generator]-c")

pair(bio.press, "bio-press", nauvis,
  machine("d[bio-press]-b[mk2]", 1.5, 0.04 * 60, "190kW"), machine("d[bio-press]-c[mk3]", 2, 0.05 * 60, "225kW"))
pair(bio.processor, "bio-processor", processing,
  machine("ca", 1.5, 0.04 * 60, "190kW"), machine("cb", 2, 0.05 * 60, "225kW"))
pair(bio.butchery, "bio-butchery", alien,
  machine("ba", 3, 0.02 * 60, "190kW"), machine("bb", 4, 0.03 * 60, "225kW"))
pair(bio.composter, "composter", processing,
  machine("ba", 3, 0.02 * 60, "40kW"), machine("bb", 4, 0.03 * 60, "45kW"))
pair(bio.crop, "basic-farm", crops, machine("aa", 1.5, -60, "125kW"), machine("ab", 2, -80, "150kW"), true)

local function farm(family, icon, second, third)
  pair(family, icon, crops, machine(second, 3, -120, "155kW"), machine(third, 4, -160, "190kW"), true)
end
farm(bio.temperate, "temperate-farm", "baa", "bab")
farm(bio.swamp, "swamp-farm", "bba", "bbc")
farm(bio.desert, "desert-farm", "bca", "bcb")

pair(bio.hatchery, "bio-hatchery", alien,
  machine("ca", 3, 0.02 * 60, "190kW"), machine("cb", 4, 0.03 * 60, "225kW"))
pair(bio.nutrient, "nutrient-extractor", processing,
  machine("d[nutrient-extractor]-b[mk2]", 1.5, 0.04 * 60, "190kW"), machine("d[nutrient-extractor]-c[mk3]", 2, 0.05 * 60, "225kW"))
pair(bio.fish, "bio-refugium-fish", alien, machine("aa", 1.25, -60, "190kW"), machine("ab", 2, -100, "225kW"), true)
pair(bio.puffer, "bio-refugium-puffer", alien, machine("da", 1.25, -60, "190kW"), machine("db", 2, -100, "225kW"), true)
pair(bio.biter, "alien-farm", alien, machine("ea", 3, -40, "190kW"), machine("eb", 4, -60, "225kW"), true)
pair(bio.seed, "seed-extractor", processing,
  machine("aa", 1.25, 0.04 * 60, "180kW"), machine("ab", 2, 0.05 * 60, "220kW"))

-- Number the original machines only after all copies have been made.
for _, family in ipairs(bio.families) do
  local entities = data.raw[family.type or "assembling-machine"]
  for tier = 1, family.donor do
    local name = family[tier]
    local item = data.raw.item[name]
    extangels.number_existing(item, tier, tint)
    extangels.number_existing(entities[name], tier, tint)
    if item and family.first_order then item.order = family.first_order end
  end
end
