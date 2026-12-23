-- Used once by all four prototype families and again by data-updates. Revamp
-- can run after Power: use its feedstock contract, not its load order. Do not
-- automatically upgrade a mixed-fuel engine to the filtered generator.
local series = {}
if not settings.startup["bobmods-power-fluidgenerator"].value then return series end
series[1] = {
  name = "bob-fluid-generator", technology = "bob-fluid-generator-1", next_tier = 2,
  health = 500, efficiency = 0.75, usage = 1, power = "1.8MW", pollution = 20, exhaust = {1/6, 1/4},
  parents = {"steel-processing", "electronics", "logistic-science-pack"}, cost = 150,
  metal = "steel", structural = "bob-bronze-alloy", structural_gate = "bob-alloy-processing",
  pipe = "bob-steel-pipe", electronics = "electronic-circuit",
}
series[2] = {
  name = "bob-fluid-generator-2", technology = "bob-fluid-generator-2", next_tier = 3,
  health = 650, efficiency = 0.8, usage = 1.5, power = "2.7MW", pollution = 15, exhaust = {1/3, 1/4},
  parents = {series[1].technology, "chemical-science-pack"}, cost = 200,
  metal = "cobalt-steel", metal_gate = "bob-cobalt-processing", bearings = 5,
  structural = "bob-nickel-plate", structural_gate = "bob-nickel-processing",
  plate = "bob-aluminium-plate", plate_gate = "bob-aluminium-processing", pipe = "bob-aluminium-pipe",
  electronics = "advanced-circuit",
}
series[3] = {
  name = "bob-fluid-generator-3", technology = "bob-fluid-generator-3",
  health = 800, efficiency = 0.85, usage = 2, power = "3.6MW", pollution = 10, exhaust = {1/3, 1/2},
  parents = {series[2].technology, "production-science-pack"}, cost = 250,
  metal = "titanium", structural = "bob-invar-alloy", structural_gate = "bob-invar-processing",
  plate = "bob-titanium-plate", plate_gate = "bob-titanium-processing", pipe = "bob-titanium-pipe",
  electronics = "processing-unit",
}
local fluids = data.raw.fluid
if mods.bobrevamp and fluids["bob-hydrogen"] and fluids["bob-oxygen"] and fluids["bob-nitrogen"] then
  series[4] = {
    name = "bob-hydrazine-generator", technology = "bob-hydrazine-generator", filter = "bob-hydrazine",
    health = 950, efficiency = 1.103, usage = 12/60, pollution = 1, exhaust = {1/10, 1/12},
    parents = {series[3].technology, "bob-hydrazine", "processing-unit", "utility-science-pack"}, cost = 350,
    metal = "nitinol", structural = "bob-copper-tungsten-alloy", structural_gate = "bob-tungsten-processing",
    plate = "bob-nitinol-alloy", plate_gate = "bob-nitinol-processing", pipe = "bob-copper-tungsten-pipe",
    pipe_gate = "bob-tungsten-processing", electronics = "bob-advanced-processing-unit",
  }
end
return series
