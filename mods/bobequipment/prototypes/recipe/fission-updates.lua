local p = require("prototypes.personal-parts")
local cost = require("__boblibrary__/equipment-cost")
local reactor = p.reactor
if cost.fluid(reactor[1], "bob-heavy-water", 50, "bob-heavy-water-processing") then
  cost.remove_gate(reactor[1], "production-science-pack")
end
if cost.fixed(reactor[2], "low-density-structure", "bob-titanium-plate", 250, "bob-titanium-processing") then
  cost.remove_gate(reactor[2], "low-density-structure")
end
cost.add(reactor[3], "tungsten-carbide", 80, "bob-tungsten-processing")
if mods["space-age"] then
  cost.add(reactor[4], "lithium-plate", 40, "cryogenic-science-pack")
  cost.add(p.battery[4], "supercapacitor", 10, "electromagnetic-science-pack", "bob-battery-equipment-4")
else
  cost.add(reactor[3], "lithium-plate", 40, "bob-lithium-processing")
end
cost.add(reactor[1], "bob-lead-plate", 100)

-- A partial extension of just the speed family must not displace the
-- standard reactor costs. Quality is optional on the standard path.
local modules = data.raw.module or {}
local extended = modules["bob-speed-module-4"] and modules["bob-efficiency-module-4"]
  and modules["bob-speed-module-5"] and modules["bob-efficiency-module-5"]
local function module(tier, id, amount)
  if modules[id] then cost.once(reactor[tier], id, amount, id) end
end
for tier = 2, extended and 4 or 3 do
  local grade = extended and tier + 1 or tier
  local prefix = grade > 3 and "bob-" or ""
  module(tier, prefix .. "efficiency-module-" .. grade, 1)
  module(tier, prefix .. "speed-module-" .. grade, 1)
end
if not extended then
  module(4, "productivity-module-3", 2)
  module(4, "quality-module-3", 2)
end
