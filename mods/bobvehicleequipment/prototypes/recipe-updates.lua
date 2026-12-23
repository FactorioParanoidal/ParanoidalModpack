local p = require("prototypes.vehicle-parts")
local cost = require("__boblibrary__/equipment-cost")
local raw, items = data.raw, data.raw.item
local add, fixed, replace = cost.add, cost.fixed, cost.replace
require("prototypes.roboport-updates")

-- The conductor, substrate and connections of each panel are independent.
if mods.bobplates then
  fixed(p.solar[2], "steel-plate", "bob-aluminium-plate", 16, "bob-aluminium-processing")
  fixed(p.solar[3], "steel-plate", "bob-titanium-plate", 16, "bob-titanium-processing")
end
fixed(p.solar[2], "copper-cable", "bob-tinned-copper-cable", 32)
add(p.solar[1], "bob-glass", 16)
fixed(p.solar[2], "copper-plate", "bob-silver-plate", 16, "bob-lead-processing")
fixed(p.solar[3], "copper-plate", "bob-gold-plate", 16, "bob-gold-processing")
fixed(p.solar[3], "copper-cable", "bob-gilded-copper-cable", 32, "bob-advanced-processing-unit")
local wafer = items["bob-silicon-wafer"]
for tier, count in ipairs(wafer and {64, 48, 32} or {12, 8, 4}) do
  add(p.solar[tier], wafer and wafer.name or "bob-silicon-plate", count, tier == 1 and "bob-silicon-processing" or nil)
end

-- Tier 1 turret armour costs two half-bills if both alloys are installed.
-- Aluminium belongs to the laser, not the nickel/cobalt compatibility gate.
fixed(p.laser[3], "steel-plate", "bob-aluminium-plate", 10, "bob-aluminium-processing")
if items["bob-cobalt-steel-alloy"] and items["bob-nickel-plate"] and raw.recipe[p.turret[1]] then
  if bobmods.lib.recipe.add_ingredients(p.turret[1], {cost.item("bob-cobalt-steel-alloy", 50), cost.item("bob-nickel-plate", 50)}) then
    bobmods.lib.recipe.remove_ingredient(p.turret[1], "steel-plate", "item")
    cost.gate(p.turret[1], "bob-cobalt-processing")
    cost.gate(p.turret[1], "bob-nickel-processing")
  end
else
  replace(p.turret[1], "steel-plate", "bob-nickel-plate", "bob-nickel-processing")
end
if mods.bobplates then
  cost.fluid(p.turret[1], "bob-nitrogen", 100, "bob-nitrogen-processing")
  cost.fluid(p.turret[2], "bob-hydrogen", 50)
  cost.fluid(p.turret[3], "bob-deuterium", 20, "bob-nuclear-power-3")
end
local function battery(tier, grade, turret)
  local cell = "bob-battery-" .. grade
  replace(p.battery[tier], "battery", cell, cell)
  fixed(p.laser[tier], "battery", cell, 6, cell)
  replace(p.turret[turret], "battery", cell, cell)
end
battery(3, 2, 2)
local cpu = "bob-advanced-processing-unit"
if items[cpu] then
  for _, family in ipairs({p.shield, p.battery, p.reactor, p.cell, p.solar, p.turret}) do
    local first = family == p.turret and 3 or 4
    local gated = false
    for tier = first, #family do
      local name = family[tier]
      if replace(name, "processing-unit", cpu) and not gated and raw.technology[name] then
        cost.gate(name, cpu)
        gated = true
      end
    end
  end
  fixed(p.laser[6], "processing-unit", cpu, 10, cpu)
  replace(p.engine, "processing-unit", cpu, cpu)
end
fixed(p.laser[4], "steel-plate", "bob-titanium-plate", 10, "bob-titanium-processing")
fixed(p.turret[2], "steel-plate", "bob-titanium-plate", 50, "bob-titanium-processing")
battery(5, 3, 3)
local nitinol = "bob-nitinol-processing"
fixed(p.solar[4], "steel-plate", "bob-nitinol-alloy", 16, nitinol)
fixed(p.laser[5], "steel-plate", "bob-nitinol-alloy", 10, nitinol)
-- Both alloys contribute to tier 3. Do not select only the first one found.
fixed(p.turret[3], "steel-plate", "bob-nitinol-alloy", 50, nitinol)
replace(p.engine, "steel-plate", "bob-nitinol-alloy", nitinol)
replace(p.engine, "iron-gear-wheel", "bob-nitinol-gear-wheel")
add(p.engine, "bob-nitinol-bearing", 30)
fixed(p.turret[3], "steel-plate", "bob-copper-tungsten-alloy", 50, "bob-tungsten-processing")
replace(p.solar[4], "copper-plate", "bob-lead-plate")
-- This historical extra cost is specific to the unprefixed provider.
cost.fluid(p.solar[4], "hydrogen-chloride", 240)
add(p.turret[2], "bob-invar-alloy", 50, "bob-invar-processing")
add(p.turret[4], "bob-heat-shield-tile", 10)
require("prototypes.fission-updates")

for tier, gem in ipairs({"ruby", "sapphire", "emerald", "amethyst", "topaz", "diamond"}) do
  local name = p.laser[tier]
  if add(name, "bob-" .. gem .. "-5", 1, tier == 1 and "bob-gem-processing-3" or nil) then
    if tier == 2 then bobmods.lib.recipe.remove_ingredient(name, "battery", "item") end
    if tier == 3 then bobmods.lib.recipe.remove_ingredient(name, "advanced-circuit", "item") end
  end
end
add(p.solar[5], "bob-diamond-5", 4, "bob-gem-processing-3")
for tier = 5, 6 do replace(p.shield[tier], "productivity-module-3", "bob-productivity-module-" .. (tier - 1)) end
require("prototypes.artifact-updates")

-- A thorium provider need not offer the mixed cell. Keep uranium until the
-- replacement is installed; the sixth tier inherits the fifth tier's gate.
if items["bob-thorium-fuel-cell"] then
  local function fuel(tier, id, amount, gate)
    fixed(p.reactor[tier], "uranium-fuel-cell", id, amount, gate)
    fixed(p.cell[tier], "uranium-fuel-cell", id, amount / 2, gate)
  end
  fuel(3, "bob-plutonium-fuel-cell", 24, "bob-plutonium-fuel-cell")
  fuel(4, "bob-thorium-fuel-cell", 24, "bob-nuclear-power-2")
  fuel(5, "bob-thorium-plutonium-fuel-cell", 24, "bob-thorium-plutonium-fuel-cell")
  fuel(6, "bob-thorium-plutonium-fuel-cell", 36)
end
