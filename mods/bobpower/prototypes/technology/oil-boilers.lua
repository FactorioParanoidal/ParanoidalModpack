if not settings.startup["bobmods-power-steam"].value then return end
local research = require("prototypes.technology.steam-research")
research.register({
  family = research.steam.oil, offset = 1, stem = "oil-boiler", size = 128, count = 100,
  parents = {{research.steam.boilers[2]}},
  order = function(tier) return tier == 4 and "[oil-steam]-4" or "[oil-boiler]-" .. tier end,
})
