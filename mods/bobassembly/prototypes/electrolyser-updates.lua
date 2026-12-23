local K = require("prototypes.upgrade-kit")
local raw, machines = data.raw, K.machines
if not (K.option("electrolysers") and raw.technology["bob-electrolysis-1"] and raw.item["bob-electrolyser"]
    and machines["bob-electrolyser"] and machines["bob-electrolyser-2"] and raw["recipe-category"]["bob-electrolysis"]) then return end
local expensive = settings.startup["bobmods-plates-expensive-electrolysis"]
if expensive and expensive.value then
  for i, load in ipairs({{1475,17}, {2160,24}, {2690,30}, {3080,34}}) do
    bobmods.lib.machine.set_electric_load(machines["bob-electrolyser-" .. (i + 1)], load[1] .. "kW", load[2] .. "kW")
  end
end
K.link("assembling-machine", "bob-electrolyser", "bob-electrolyser-2")
local second = "bob-electrolyser-2"
K.apply(second, nil, {
  {"plastic-bar", "bob-glass"},
  raw.item["bob-bronze-pipe"] and {"pipe", "bob-bronze-pipe", "bob-alloy-processing"} or {"pipe", "bob-steel-pipe"},
})
if raw.recipe[second] and K.contains(raw.recipe[second], "plastic-bar") then K.gate(second, "plastics") end
K.apply("bob-electrolyser-3", nil, {
  {"iron-plate", "bob-zinc-plate", "bob-zinc-processing"}, {"plastic-bar", "bob-nickel-plate", "bob-nickel-processing"},
  {"steel-plate", "bob-aluminium-plate", "bob-aluminium-processing"},
  {"pipe", raw.item["bob-aluminium-pipe"] and "bob-aluminium-pipe" or "bob-plastic-pipe"},
})
-- Brass takes the iron slot first. Titanium can take both only without brass.
K.apply("bob-electrolyser-4", nil, {
  {"plastic-bar", "bob-silicon-nitride", "bob-ceramics"}, {"iron-plate", "bob-brass-alloy", "bob-brass-processing"},
  {"iron-plate", "bob-titanium-plate", "bob-titanium-processing"}, {"steel-plate", "bob-titanium-plate", "bob-titanium-processing"},
  {"pipe", "bob-titanium-pipe"},
})
K.apply("bob-electrolyser-5", nil, {
  {"plastic-bar", "bob-nitinol-alloy", "bob-nitinol-processing"}, {"iron-plate", "tungsten-plate", "bob-tungsten-processing"},
  {"steel-plate", "bob-copper-tungsten-alloy", "bob-tungsten-processing"}, K.processor, {"pipe", "bob-copper-tungsten-pipe"},
})
K.limit("bob-electrolyser", 4)
for i = 2, 4 do K.limit("bob-electrolyser-" .. i, 2 * i + 2) end
