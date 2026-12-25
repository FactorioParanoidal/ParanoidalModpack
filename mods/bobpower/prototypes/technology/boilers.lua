if not settings.startup["bobmods-power-steam"].value then return end
local research = require("prototypes.technology.steam-research")
research.register({
  family = research.steam.boilers, first = 2, stem = "boiler", size = 128, count = 50,
  parents = {[2] = {"steel-processing", "logistic-science-pack"}},
  order = function(tier) return tier == 5 and "[steam]-5" or "[boiler]-" .. tier end,
})
