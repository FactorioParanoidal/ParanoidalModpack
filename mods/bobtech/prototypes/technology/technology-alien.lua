local packs = require("prototypes.alien-packs")
if not packs[1] then return end

local effects = {}
for _, pack in ipairs(packs) do
  effects[#effects + 1] = {type = "unlock-recipe", recipe = pack.name}
end
effects[#effects + 1] = {type = "unlock-recipe", recipe = "bob-lab-alien"}
effects[#effects + 1] = {type = "unlock-recipe", recipe = "bob-science-pack-gold"}

data:extend({{
  type = "technology", name = "bob-alien-research", essential = true,
  icon = "__bobtech__/graphics/icons/alien-technology.png", icon_size = 128,
  order = "e-f-a", prerequisites = {"military-3", "bob-advanced-research"}, effects = effects,
  unit = {
    count = 300, time = 30,
    ingredients = {
      {"automation-science-pack", 1}, {"logistic-science-pack", 1},
      {"military-science-pack", 1}, {"chemical-science-pack", 1},
    },
  },
}})
