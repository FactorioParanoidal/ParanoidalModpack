if not settings.startup["bobmods-mining-waterminers"].value then return end
local installed = require("prototypes.series").installed
local replace = require("prototypes.materials").replace
-- A material substitution changes the bill and its prerequisites, never
-- which of the four prototypes exist. Each provider keeps its own gate.
local function well(tier)
  local name = "bob-water-miner-" .. tier
  if installed(name, name) then return name end
end
local first = well(1)
if first then replace(first, first, nil, "electronic-circuit", "bob-basic-circuit-board", "pipe", "bob-copper-pipe") end
local second = well(2)
if second then
  replace(second, second, nil, "iron-gear-wheel", "bob-steel-gear-wheel")
  replace(second, second, "bob-alloy-processing", "pipe", "bob-bronze-pipe")
end
local third = well(3)
if third then
  replace(third, third, "bob-aluminium-processing", "steel-plate", "bob-aluminium-plate")
  replace(third, third, "bob-cobalt-processing", "iron-gear-wheel", "bob-cobalt-steel-gear-wheel")
  replace(third, third, nil, "pipe", "bob-plastic-pipe")
end
local fourth = well(4)
if fourth then
  replace(fourth, fourth, "bob-brass-processing", "steel-plate", "bob-brass-alloy",
    "iron-gear-wheel", "bob-brass-gear-wheel", "pipe", "bob-brass-pipe")
end
