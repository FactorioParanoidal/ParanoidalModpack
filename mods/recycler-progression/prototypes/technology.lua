-- Tier I starts enabled. Tier IV keeps the native recycling research.
local technologies = {}
for _, tier in ipairs(require("prototypes.tiers").early) do
  local research = tier.research
  if research then
    local packs = {}
    for i, pack in ipairs(research.packs) do packs[i] = {pack, 1} end
    technologies[#technologies + 1] = {
      type = "technology", name = tier.name,
      localised_name = {"technology-name." .. tier.name},
      localised_description = {"technology-description." .. tier.name},
      icon = tier.icon, icon_size = 64,
      effects = {{type = "unlock-recipe", recipe = tier.name}},
      prerequisites = table.deepcopy(research.parents),
      unit = {count = research.count, ingredients = packs, time = 15},
    }
  end
end
data:extend(technologies)
