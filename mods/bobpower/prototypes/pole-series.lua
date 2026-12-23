-- Each row owns the dimensions and material counts of one vanilla footprint.
-- Tier 1 is the base item, the three tuples below start at tier 2 (hp, span, reach).
local poles = {
  {base = 'medium-electric-pole', order = 'b', weight = 20000, steel = 2, copper = 2,
    levels = {{150, 11, 4.5}, {200, 13, 5.5}, {250, 15, 6.5}}},
  {base = 'big-electric-pole', order = 'c', weight = 40000, steel = 5, copper = 5,
    levels = {{225, 40, 2}, {300, 50, 2}, {375, 64, 2}}},
  {base = 'substation', order = 'd', weight = 100000, steel = 10, copper = 5,
    circuits = {'advanced-circuit', 'processing-unit', 'processing-unit'},
    levels = {{300, 24, 12}, {400, 30, 15}, {500, 36, 18}}},
}
function poles.name(row, tier)
  if tier == 1 then return row.base end
  return 'bob-' .. row.base .. '-' .. tier
end
return poles
