local K = require("prototypes.upgrade-kit")
if not (K.option("chemicalplants") and K.machines["bob-chemical-plant-2"]) then return end
K.link("assembling-machine", "chemical-plant", "bob-chemical-plant-2")
local owner
for _, name in ipairs({"bob-chemical-plant", "bob-chemical-processing-2", "oil-processing"}) do
  local technology = data.raw.technology[name]
  if technology and not technology.hidden and technology.enabled ~= false then owner = name; break end
end
K.gate("bob-chemical-plant-2", owner)
K.apply("chemical-plant", owner, {
  {5, "bob-glass"}, {"iron-gear-wheel", "bob-steel-gear-wheel"},
  {"steel-plate", "bob-bronze-alloy", owner == "bob-chemical-plant" and "bob-alloy-processing" or nil},
  {"pipe", "bob-bronze-pipe"},
})
K.apply("bob-chemical-plant-2", nil, {
  {"pipe", "bob-aluminium-pipe", "bob-aluminium-processing"}, {"steel-plate", "bob-zinc-plate", "bob-zinc-processing"},
  {"iron-gear-wheel", "bob-cobalt-steel-gear-wheel", "bob-cobalt-processing"}, {5, "bob-cobalt-steel-bearing"},
})
K.apply("bob-chemical-plant-3", nil, {
  {"steel-plate", "bob-brass-alloy", "bob-brass-processing"}, {"pipe", "bob-brass-pipe"},
  {"iron-gear-wheel", "bob-titanium-gear-wheel", "bob-titanium-processing"}, {5, "bob-titanium-bearing"},
})
K.apply("bob-chemical-plant-4", nil, {
  {"steel-plate", "tungsten-plate", "bob-tungsten-processing"}, {"pipe", "bob-tungsten-pipe"},
  {"iron-gear-wheel", "bob-tungsten-gear-wheel"}, {5, "bob-nitinol-bearing", "bob-nitinol-processing"}, K.processor,
})
K.limit("chemical-plant", 4)
for tier = 2, 4 do K.limit("bob-chemical-plant-" .. tier, 2 * tier + 2) end
