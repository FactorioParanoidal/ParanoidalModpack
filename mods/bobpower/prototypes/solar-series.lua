-- Index within each row: small (2x2), ordinary (3x3), large (4x4).
local M = {
  areas = {4, 9, 16}, seconds = {4.5, 10, 18},
  circuits = {'electronic-circuit', 'advanced-circuit', 'processing-unit'},
  -- Do not round the plate fallback from wafer counts. These are separate prices.
  plates = {{2, 4, 8}, {1, 3, 5}, {1, 2, 3}},
}
local ids = {'bob-solar-panel-small', 'bob-solar-panel', 'bob-solar-panel-large'}
function M.name(tier, size)
  if tier == 1 then return size == 2 and 'solar-panel' or ids[size] end
  return ids[size] .. '-' .. tier
end
function M.owner(tier) return tier == 1 and 'solar-energy' or 'bob-solar-energy-' .. tier end
return M
