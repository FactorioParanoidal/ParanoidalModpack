-- Defaults only. Do not replace fuel ratings or explicit zero-emission fuels.
-- The pack's late energy pass owns the final diesel rating.
local function fallback(name, energy, emissions)
  local fluid = data.raw.fluid[name]
  if not fluid then return end
  if fluid.fuel_value == nil then fluid.fuel_value = energy end
  if fluid.emissions_multiplier == nil then fluid.emissions_multiplier = emissions end
end

fallback('crude-oil', '1.4MJ', 1.4)
fallback('light-oil', '1.5MJ', 1.2)
fallback('heavy-oil', '1MJ', 1.3)
fallback('petroleum-gas', '1.5MJ', 1)
fallback('diesel-fuel', '2MJ', 0.8)
