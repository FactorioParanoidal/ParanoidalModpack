-- Separate research is created before the Bob and Clowns unlock queue. Preserve
-- the original tier IDs and the two independent reserved branches above IV.
local tiers = {
  [0] = { packs = 1, metallurgy = 1, metals = { "iron", "copper", "tin", "silver" } },
  [1] = { packs = 2, previous = 0, metals = { "lead", "zinc", "steel", "solder" } },
  [2] = { packs = 2, previous = 1, metallurgy = 2, metals = { "chrome", "cobalt", "manganese", "nickel", "silicon", "glass" } },
  [3] = { packs = 3, previous = 2, metals = { "gold", "titanium", "aluminium", "platinum" } },
  [4] = { packs = 3, previous = 3, metallurgy = 3 },
  [5] = { packs = 4, previous = 4 },
  [6] = { packs = 4, previous = 4, metallurgy = 4 },
}
local science = { "automation-science-pack", "logistic-science-pack", "chemical-science-pack", "production-science-pack" }
local technologies = {}
for level = 0, 6 do
  local spec, parents, effects, ingredients = tiers[level], {}, {}, {}
  if spec.previous then parents[#parents + 1] = "remelting-tier-" .. spec.previous end
  if spec.metallurgy then parents[#parents + 1] = "angels-metallurgy-" .. spec.metallurgy end
  for i = 1, spec.packs do ingredients[i] = { science[i], 1 } end
  for _, metal in ipairs(spec.metals or {}) do
    local recipe = "molten-" .. metal .. "-remelting"
    if data.raw.recipe[recipe] then effects[#effects + 1] = { type = "unlock-recipe", recipe = recipe } end
  end
  technologies[#technologies + 1] = {
    type = "technology", name = "remelting-tier-" .. level, order = "c-a",
    icon = "__angelssmeltinggraphics__/graphics/technology/induction-furnace-tech.png", icon_size = 128,
    prerequisites = parents, effects = effects,
    unit = { count = 50, ingredients = ingredients, time = 30 },
  }
end
data:extend(technologies)
