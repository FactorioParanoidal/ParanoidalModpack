-- Angel's tier I is unsuffixed. Bob adds IV and V; only I and II get
-- shorter craft times. The data-updates integration owns the I–III swap.
local M = {base = "angels-bio-yield-module", category = "angels-bio-yield", tiers = {}}
local shapes = {"splinter", "shard", "full"}
local prices = {50, 75, 300, 200, 250}
local times = {15, 30, 60, 60, 120}
local multipliers = {0.15, 0.3, 0.5, 0.4, 0.5}
local function numbered(name, level) return level == 1 and name or name .. "-" .. level end
for i = 1, mods.bobmodules and 5 or 3 do
  local bob = i > 3
  local path = bob and "bobmodules/module-bio-productivity-bobs-" .. i or "module-bio-productivity-" .. i
  M.tiers[i] = {
    name = numbered(M.base, i), previous = i > 1 and M.tiers[i - 1].name or nil,
    bob = bob, icon = path .. ".png", technology_icon = path .. (bob and ".png" or "-tech.png"),
    productivity = multipliers[i], pollution = bob and i / 2 or multipliers[i],
    time = mods.bobmodules and i < 3 and times[i] / 2 or times[i],
    count = prices[i], research_time = bob and 60 or 30,
    productivity_module = numbered(bob and "bob-productivity-module" or "productivity-module", i),
    partner = numbered(bob and "bob-pollution-create-module" or "efficiency-module", i),
    crystal = shapes[i] and "angels-crystal-" .. shapes[i] .. "-green" or nil,
  }
end
return M
