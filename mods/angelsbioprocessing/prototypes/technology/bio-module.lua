local packs = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack", "space-science-pack"}
local technologies = {}
for i, row in ipairs(require("prototypes.yield-tiers").tiers) do
  local ingredients = {}
  for j = 1, i + 1 do ingredients[j] = {packs[j], 1} end
  ingredients[#ingredients + 1] = {"angels-token-bio", 1}
  local parents = row.previous and {row.previous, row.productivity_module, row.partner}
    or {row.productivity_module, row.partner, "angels-gardens-2"}
  technologies[i] = {
    type = "technology", name = row.name,
    icon = "__angelsbioprocessinggraphics__/graphics/technology/" .. row.technology_icon, icon_size = 256,
    prerequisites = parents, effects = {{type = "unlock-recipe", recipe = row.name}},
    unit = {count = row.count, time = row.research_time, ingredients = ingredients},
  }
end
data:extend(technologies)
