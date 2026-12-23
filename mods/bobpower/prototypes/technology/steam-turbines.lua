if not settings.startup["bobmods-power-steam"].value then return end
local research = require("prototypes.technology.steam-research")
research.register({
  family = research.steam.turbines, offset = 2, stem = "steam-turbine", size = 256,
  count = 200, redirect = true, parents = {{research.steam.engines[3], "chemical-science-pack"}},
})
