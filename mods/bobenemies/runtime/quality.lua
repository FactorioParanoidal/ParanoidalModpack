-- A flag inherits territory, not its parent's quality distribution.
local M = {}
local enabled = settings.startup["bobmods-enemies-qualityenemies"].value
local levels = {"normal", "uncommon", "rare", "epic", "legendary"}
local thresholds = {0.7, 0.8, 0.9, 0.95}
local distributions = {
  {256, 64, 16, 0, 0, 336}, {64, 27, 6, 3, 0, 100}, {5, 6, 8, 4, 1, 24},
  {10, 5, 4, 3, 0, 22}, {8, 8, 7, 6, 1, 30}, {0, 4, 3, 2, 1, 10},
}
local function valid(weights)
  if type(weights) ~= "table" then return false end
  local total = 0
  for i = 1, 5 do
    local weight = weights[i]
    if type(weight) ~= "number" or weight < 0 or weight % 1 ~= 0 then return false end
    total = total + weight
  end
  return total > 0 and weights[6] == total and total <= 2147483647
end
function M.for_flag(evolution)
  local unlocks, late, tables = thresholds, 0.97, distributions
  -- A provider may change its revision during play. Do not retain its answer
  -- or write a reference to a constant Lua table into several saved flags.
  for name, interface in pairs(remote.interfaces) do
    if interface.bob_quality_revision then
      local revision = remote.call(name, "bob_quality_revision")
      if type(revision) == "table" then
        if type(revision.quality_unlocks) == "table" then unlocks = revision.quality_unlocks end
        if type(revision.quality_high_tier) == "number" then late = revision.quality_high_tier end
        if type(revision.quality_distribution_tables) == "table" then tables = revision.quality_distribution_tables end
      end
    end
  end
  local cap = 1
  for i = 4, 1, -1 do
    local gate = type(unlocks[i]) == "number" and unlocks[i] or thresholds[i]
    if evolution >= gate then cap = i + 1; break end
  end
  local roll = math.random(20)
  local index = (evolution > late and 3 or 0) + (roll == 1 and 3 or roll <= 5 and 2 or 1)
  local weights = valid(tables[index]) and tables[index] or distributions[index]
  return cap, {table.unpack(weights, 1, 6)}
end
function M.roll(flag)
  if not enabled then return end
  local weights = flag.quality_values
  if not valid(weights) then return end
  local remaining = math.random(weights[6])
  local tier = 5
  while tier > 1 and remaining > weights[tier] do
    remaining = remaining - weights[tier]
    tier = tier - 1
  end
  tier = math.min(tier, flag.quality_limit or 1)
  while tier > 1 and not prototypes.quality[levels[tier]] do tier = tier - 1 end
  return levels[tier]
end
return M
