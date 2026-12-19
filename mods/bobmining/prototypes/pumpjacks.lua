local vanilla = data.raw["mining-drill"].pumpjack
vanilla.fast_replaceable_group = "pumpjack"
data.raw.item.pumpjack.order = "b[fluids]-b[pumpjack-1]"
data.raw.item.pumpjack.weight = 50000
if not settings.startup["bobmods-mining-pumpjacks"].value then return end
vanilla.next_upgrade = "bob-pumpjack-1"

local register = require("prototypes.pump-series")
register({
  { energy = "171kW", speed = 2, circuit = "advanced-circuit", count = 150,
    requires = { "oil-processing", "advanced-circuit", "chemical-science-pack" } },
  { energy = "243kW", speed = 3, circuit = "processing-unit", count = 200,
    requires = { "bob-pumpjacks-2", "production-science-pack", "processing-unit" } },
  { energy = "360kW", speed = 5, circuit = "processing-unit", count = 250,
    requires = { "bob-pumpjacks-3", "processing-unit", "utility-science-pack" } },
})
