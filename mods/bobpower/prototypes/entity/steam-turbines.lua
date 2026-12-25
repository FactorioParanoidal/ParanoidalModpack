-- The output priority also applies with the additional tiers switched off.
local base = data.raw.generator["steam-turbine"]
base.energy_source = table.deepcopy(base.energy_source)
base.energy_source.usage_priority = "primary-output"
if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
base.max_health, base.maximum_temperature = 750, steam.temperatures[3]
steam.generators(steam.turbines, 2, {[2] = 1000, [3] = 1250})
