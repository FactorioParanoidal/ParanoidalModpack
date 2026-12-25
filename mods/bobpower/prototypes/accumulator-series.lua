-- These are Bob's native ratings, before any pack-specific late changes.
-- Charge and discharge differ; the slow tier III output is 65 kW, not 67.5.
local M = {
  {kind = 'large', order = 'l', weight = 20000, circuits = 2, batteries = 10,
    capacity = {'10MJ', '15MJ', '22.5MJ'}, input = {600, 900, 1350}, output = {600, 900, 1350}},
  {kind = 'fast', order = 'f', weight = 10000, circuits = 4, batteries = 4,
    capacity = {'4MJ', '6MJ', '9MJ'}, input = {240, 360, 540}, output = {960, 1440, 2160}},
  {kind = 'slow', order = 's', weight = 10000, circuits = 4, batteries = 4,
    capacity = {'4MJ', '6MJ', '9MJ'}, input = {240, 360, 540}, output = {30, 45, 65}},
}
function M.name(row, tier)
  if tier == 1 and row.kind == 'large' then return 'accumulator' end
  return 'bob-' .. row.kind .. '-accumulator' .. (tier == 1 and '' or '-' .. tier)
end
return M
