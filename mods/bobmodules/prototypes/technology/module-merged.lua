local catalog = require("prototypes.recipe.families")
if not catalog.merged[1] then return end
local effects, parents = {}, {}
for index, name in ipairs(catalog.merged) do effects[index] = {type = "unlock-recipe", recipe = name} end
for _, key in ipairs({"speed", "productivity", "efficiency", "pollution-clean", "quality"}) do
  local family = catalog.by_key[key]
  if family then parents[#parents + 1] = family.modules[5] end
end

data:extend({{
  type = "technology", name = catalog.merged[1],
  icon = "__bobmodules__/graphics/technology/god-module/god-module_01.png", icon_size = 256,
  effects = effects, prerequisites = parents,
  unit = {
    count = 2000, time = 30,
    ingredients = {
      {"automation-science-pack", 1}, {"logistic-science-pack", 1}, {"chemical-science-pack", 1},
      {"production-science-pack", 1}, {"utility-science-pack", 1}, {"space-science-pack", 1},
    },
  },
}})
