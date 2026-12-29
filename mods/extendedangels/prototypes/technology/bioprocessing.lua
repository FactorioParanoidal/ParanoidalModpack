if not angelsmods.bioprocessing then return end

local bio = require("prototypes.bio-families")
local icons = "__angelsbioprocessinggraphics__/graphics/technology/"
local science = {
  "automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack",
}

-- The bio token always costs one, even for a four-pack farm upgrade. The
-- puffer technology lists it before chemical rather than after production.
local function unit(count, packs, amount, token_position)
  local ingredients = {}
  for i = 1, packs do ingredients[i] = { science[i], amount or 1 } end
  if token_position then table.insert(ingredients, token_position, { "angels-token-bio", 1 }) end
  return { count = count, ingredients = ingredients, time = 30 }
end

local function unlocks(...)
  local effects = {}
  for i = 1, select("#", ...) do effects[i] = { type = "unlock-recipe", recipe = select(i, ...) } end
  return effects
end

data:extend({
  {
    type = "technology", name = "angels-advanced-bio-processing",
    icon = icons .. "algae-farm-tech.png", icon_size = 128,
    prerequisites = { "angels-bio-processing-blue", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.algae[5]), unit = unit(150, 4),
  },
  {
    type = "technology", name = "angels-bio-farm-3",
    icon = icons .. "base-farm-tech.png", icon_size = 128,
    prerequisites = { "angels-bio-farm-2", "chemical-science-pack", "angels-aluminium-smelting-1", "angels-stone-smelting-2" },
    effects = unlocks(bio.crop[3], bio.composter[3], bio.processor[3]), unit = unit(150, 3),
  },
  {
    type = "technology", name = "angels-bio-refugium-butchery-3",
    icon = icons .. "bio-refugium-butchery-tech.png", icon_size = 160, order = "c-a",
    prerequisites = { "angels-bio-refugium-butchery-2", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.butchery[3]), unit = unit(150, 4, 1, 5),
  },
  {
    type = "technology", name = "angels-bio-farm-advanced-upgrade-1",
    icon = icons .. "base-farm-tech.png", icon_size = 128, order = "c-a",
    prerequisites = {
      "angels-bio-temperate-farming-2", "angels-bio-desert-farming-2", "angels-bio-swamp-farming-2",
      "production-science-pack", "angels-stone-smelting-3",
    },
    effects = unlocks(bio.temperate[2], bio.desert[2], bio.swamp[2]), unit = unit(128, 4, 4, 5),
  },
  {
    type = "technology", name = "angels-bio-farm-advanced-upgrade-2",
    icon = icons .. "base-farm-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-farm-advanced-upgrade-1", "angels-stone-smelting-4", "utility-science-pack" },
    effects = unlocks(bio.temperate[3], bio.desert[3], bio.swamp[3]), unit = unit(256, 5, 4, 6),
  },
  {
    type = "technology", name = "angels-bio-refugium-hatchery-2",
    icon = icons .. "bio-refugium-puffer-hatchery-tech.png", icon_size = 160, order = "c-a",
    prerequisites = { "angels-bio-refugium-hatchery", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.hatchery[2]), unit = unit(100, 4, 1, 5),
  },
  {
    type = "technology", name = "angels-bio-refugium-hatchery-3",
    icon = icons .. "bio-refugium-puffer-hatchery-tech.png", icon_size = 160, order = "c-a",
    prerequisites = { "angels-bio-refugium-hatchery-2", "angels-stone-smelting-4", "production-science-pack", "utility-science-pack" },
    effects = unlocks(bio.hatchery[3]), unit = unit(150, 5, 1, 6),
  },
  {
    type = "technology", name = "angels-bio-nutrient-paste-2",
    icon = icons .. "nutrient-extractor-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-nutrient-paste", "chemical-science-pack", "angels-aluminium-smelting-1", "angels-stone-smelting-2" },
    effects = unlocks(bio.nutrient[2]), unit = unit(80, 3),
  },
  {
    type = "technology", name = "angels-bio-nutrient-paste-3",
    icon = icons .. "nutrient-extractor-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-nutrient-paste-2", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.nutrient[3]), unit = unit(120, 4),
  },
  -- The fish technology level leads the machine by one. Both puffer tiers
  -- start on the same research, before any late regrouping by the pack.
  {
    type = "technology", name = "angels-bio-refugium-fish-3",
    icon = icons .. "bio-refugium-fish-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-refugium-fish-2", "chemical-science-pack", "angels-aluminium-smelting-1", "angels-stone-smelting-2" },
    effects = unlocks(bio.fish[2]), unit = unit(100, 3),
  },
  {
    type = "technology", name = "angels-bio-refugium-fish-4",
    icon = icons .. "bio-refugium-fish-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-refugium-fish-3", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.fish[3]), unit = unit(150, 4),
  },
  {
    type = "technology", name = "angels-bio-refugium-puffer-5",
    icon = icons .. "bio-refugium-puffer-breeding-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-refugium-puffer-4", "angels-stone-smelting-4" },
    effects = unlocks(bio.puffer[2], bio.puffer[3]), unit = unit(150, 4, 1, 3),
  },
  {
    type = "technology", name = "angels-bio-pressing-3",
    icon = icons .. "press-tech.png", icon_size = 128, order = "c-a",
    prerequisites = { "angels-bio-pressing-2", "production-science-pack", "angels-stone-smelting-3" },
    effects = unlocks(bio.press[3]), unit = unit(100, 4),
  },
})
