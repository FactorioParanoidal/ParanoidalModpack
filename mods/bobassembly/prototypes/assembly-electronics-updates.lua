local K = require("prototypes.upgrade-kit")
if not K.option("electronicmachines") then return end
local first, second, third = "bob-electronics-machine-1", "bob-electronics-machine-2", "bob-electronics-machine-3"
if not K.machines[first] then return end
local bronze = mods.bobelectronics and data.raw.technology["bob-electronics"] and "bob-electronics" or "bob-alloy-processing"
K.apply(first, nil, {
  {"iron-gear-wheel", "bob-steel-gear-wheel"}, {"steel-plate", "bob-bronze-alloy", bronze},
})
K.apply(second, nil, {
  {"iron-gear-wheel", "bob-brass-gear-wheel", "bob-brass-processing"},
  K.bearing("bob-titanium-bearing", "bob-titanium-processing"),
  {"steel-plate", "bob-invar-alloy", "bob-invar-processing"},
})
K.apply(third, nil, {
  {"steel-plate", "bob-nitinol-alloy", "bob-nitinol-processing"},
  {"iron-plate", "bob-copper-tungsten-alloy", "bob-tungsten-processing"},
  K.bearing("bob-nitinol-bearing"), {"iron-gear-wheel", "bob-nitinol-gear-wheel", "bob-nitinol-processing"}, K.processor,
})
local add = bobmods.lib.recipe.add_additional_category
add("copper-cable", "electronics")
-- Electronics owns the complete list when installed. Keep hand crafting as
-- the primary route for the optional AAI wood variant in either configuration.
if not mods.bobelectronics then
  for _, name in ipairs({"electronic-circuit", "advanced-circuit", "processing-unit", "bob-advanced-processing-unit"}) do
    add(name, "electronics")
  end
  if mods["aai-industry"] then add("electronic-circuit-wood", "electronics") end
end
K.limit(first, 3)
K.limit(second, 4)
K.limit(third, 6)
