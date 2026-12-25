if not settings.startup["bobmods-power-steam"].value then return end
local research = require("prototypes.technology.steam-research")
research.register({
  family = research.steam.engines, first = 2, stem = "steam-engine", size = 256, count = 50,
  parents = {[2] = {"steel-processing", "logistic-science-pack"}},
})
