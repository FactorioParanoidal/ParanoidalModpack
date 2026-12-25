data.raw.item["electric-mining-drill"].weight = 20000
if not settings.startup["bobmods-mining-miningdrills"].value then return end
data.raw["mining-drill"]["electric-mining-drill"].next_upgrade = "bob-mining-drill-1"
local register = require("prototypes.drill-series")
register({
  { speed = 1, energy = "160kW" }, { speed = 2, energy = "300kW" },
  { speed = 4, energy = "580kW" }, { speed = 8, energy = "1100kW" },
})
