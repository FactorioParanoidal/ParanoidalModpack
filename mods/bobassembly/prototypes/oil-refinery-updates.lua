local K = require("prototypes.upgrade-kit")
if not (K.option("oilrefineries") and K.machines["bob-oil-refinery-2"]) then return end
K.link("assembling-machine", "oil-refinery", "bob-oil-refinery-2")
if mods.bobplates then
  K.apply("oil-refinery", "oil-processing", {{"iron-gear-wheel", "bob-steel-gear-wheel"}, {5, "bob-steel-bearing"}})
  K.apply("bob-oil-refinery-2", "oil-processing-2", {
    {"steel-plate", "bob-zinc-plate", "bob-zinc-processing"}, {"stone-brick", "bob-nickel-plate", "bob-nickel-processing"},
    {"iron-gear-wheel", "bob-cobalt-steel-gear-wheel", "bob-cobalt-processing"}, {5, "bob-cobalt-steel-bearing", "bob-cobalt-processing"},
  })
  K.apply("bob-oil-refinery-3", "oil-processing-3", {
    {"steel-plate", "bob-titanium-plate", "bob-titanium-processing"}, {"stone-brick", "bob-brass-alloy", "bob-brass-processing"},
    {"iron-gear-wheel", "bob-titanium-gear-wheel", "bob-titanium-processing"}, {5, "bob-titanium-bearing", "bob-titanium-processing"},
  })
  K.apply("bob-oil-refinery-4", "oil-processing-4", {
    {"steel-plate", "tungsten-plate", "bob-tungsten-processing"}, {"stone-brick", "bob-copper-tungsten-alloy", "bob-tungsten-processing"},
    {"iron-gear-wheel", "bob-tungsten-gear-wheel", "bob-tungsten-processing"}, {5, "bob-nitinol-bearing", "bob-nitinol-processing"},
  })
  if mods.boblogistics then
    for i, material in ipairs({"steel", "aluminium", "titanium", "tungsten"}) do
      local id = i == 1 and "oil-refinery" or "bob-oil-refinery-" .. i
      K.apply(id, i == 1 and "oil-processing" or "oil-processing-" .. i,
        {{"pipe", "bob-" .. material .. "-pipe", i == 2 and "bob-aluminium-processing" or nil}})
    end
  end
end
if mods.bobplates or mods.bobelectronics then K.apply("bob-oil-refinery-4", "oil-processing-4", {K.processor}) end
