if not settings.startup["bobmods-power-steam"].value then return end
local research = require("prototypes.technology.steam-research")
local steam = research.steam
research.register({
  family = steam.exchangers, offset = 1, stem = "heat-exchanger", size = 128,
  counts = {50, 50, 200, 200}, redirect = true,
  parents = {
    {steam.boilers[2], "bob-heat-pipe-1"},
    {steam.boilers[3], "bob-heat-pipe-2", "bob-heat-exchanger-1"},
    {"bob-heat-exchanger-2", "bob-heat-pipe-3"},
    {"bob-heat-exchanger-3", "bob-heat-pipe-4"},
  },
  order = function(tier) return "[heat-exchanger]-" .. tier end,
})
