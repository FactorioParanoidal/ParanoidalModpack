if not settings.startup["bobmods-mining-areadrills"].value then return end
local register = require("prototypes.drill-series")
register({
  area = true,
  { speed = 0.75, energy = "170kW", radius = 3.49 },
  { speed = 1.25, energy = "270kW", radius = 5.49 },
  { speed = 2, energy = "380kW", radius = 6.49 },
  { speed = 3.25, energy = "500kW", radius = 8.49 },
})
