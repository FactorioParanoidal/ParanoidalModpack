local series = require("prototypes.fluid-series")
local packs = {"automation-science-pack", "logistic-science-pack", "chemical-science-pack",
  "production-science-pack", "utility-science-pack"}
local technologies = {}
for tier, spec in ipairs(series) do
  local ingredients = {}
  for i = 1, tier + 1 do ingredients[i] = {packs[i], 1} end
  technologies[tier] = {
    type = "technology", name = spec.technology, prerequisites = table.deepcopy(spec.parents),
    icon = "__bobpower__/graphics/icons/technology/fluid-generator.png", icon_size = 256,
    effects = {{type = "unlock-recipe", recipe = spec.name}},
    unit = {count = spec.cost, time = 30, ingredients = ingredients},
    order = spec.filter and "[hydrazine-generator]" or "[fluid-generator]-" .. tier,
  }
end
if #technologies > 0 then data:extend(technologies) end
