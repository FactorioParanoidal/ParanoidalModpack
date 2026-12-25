local K = require("prototypes.upgrade-kit")
if not K.option("centrifuge") then return end
if mods.bobplates then
  K.apply("centrifuge", "uranium-processing", {
    {"steel-plate", "bob-cobalt-steel-alloy", "bob-cobalt-processing"},
    {"iron-gear-wheel", "bob-cobalt-steel-gear-wheel", "bob-cobalt-processing"},
  })
  K.apply("bob-centrifuge-2", nil, {
    {"refined-concrete", "bob-silicon-nitride", "bob-ceramics"},
    {"steel-plate", "bob-brass-alloy", "bob-brass-processing"},
    {"iron-gear-wheel", "bob-brass-gear-wheel", "bob-brass-processing"},
    {50, "bob-titanium-bearing", "bob-titanium-processing"},
  })
  K.apply("bob-centrifuge-3", nil, {
    {"steel-plate", "bob-nitinol-alloy", "bob-nitinol-processing"},
    {"refined-concrete", "tungsten-carbide", "bob-tungsten-processing"},
    {"iron-gear-wheel", "bob-tungsten-gear-wheel", "bob-tungsten-processing"},
    K.processor, {50, "bob-nitinol-bearing", "bob-nitinol-processing"},
  })
elseif mods.bobelectronics then K.apply("bob-centrifuge-3", nil, {K.processor}) end
