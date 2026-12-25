local K = require("prototypes.upgrade-kit")
local water = settings.startup["bobmods-plates-purewater"]
if not (water and water.value and K.option("distilleries")) then return end
local kind = data.raw.furnace["bob-distillery"] and "furnace" or "assembling-machine"
if not data.raw[kind]["bob-distillery-2"] then return end
K.link(kind, "bob-distillery", "bob-distillery-2")
K.apply("bob-distillery", nil, {{"pipe", "bob-copper-pipe"}, {"copper-plate", "bob-glass"}})
K.apply("bob-distillery-2", nil, {
  {"copper-plate", "bob-bronze-alloy", "bob-alloy-processing"}, {"pipe", "bob-bronze-pipe"},
})
K.apply("bob-distillery-3", nil, {
  {"copper-plate", "bob-aluminium-plate", "bob-aluminium-processing"}, {"pipe", "bob-plastic-pipe", "plastics"},
  {"steel-plate", "bob-nickel-plate", "bob-nickel-processing"},
})
K.apply("bob-distillery-4", nil, {
  {"copper-plate", "bob-brass-alloy", "bob-brass-processing"}, {"pipe", "bob-brass-pipe", "bob-brass-processing"},
  {"steel-plate", "bob-invar-alloy", "bob-invar-processing"},
})
K.apply("bob-distillery-5", nil, {
  {"steel-plate", "bob-nitinol-alloy", "bob-nitinol-processing"},
  {"pipe", "bob-copper-tungsten-pipe", "bob-tungsten-processing"},
  {"copper-plate", "bob-copper-tungsten-alloy", "bob-tungsten-processing"},
})
