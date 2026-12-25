if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
local base = data.raw.boiler.boiler
base.fast_replaceable_group = "boiler"
-- Health, input power, pollution per minute. The pack assigns effectivity
-- independently in its own final fixes, after these prototypes exist.
local specs = {
  [2] = {250, "3.6MW", 30}, [3] = {300, "5.4MW", 22.5},
  [4] = {350, "7.2MW", 15}, [5] = {400, "9MW", 9.375},
}
steam.machines(base, steam.boilers, 0, function(entity, tier)
  local spec = specs[tier]
  entity.icon, entity.icon_size = "__base__/graphics/icons/boiler.png", 64
  entity.localised_description = {"entity-description.boiler"}
  entity.max_health, entity.energy_consumption = spec[1], spec[2]
  local emissions = entity.energy_source.emissions_per_minute or {}
  emissions.pollution = spec[3]
  entity.energy_source.emissions_per_minute = emissions
end)
