if not settings.startup["bobmods-mining-waterminers"].value then return end
local installed = require("prototypes.series").installed
local replace = require("prototypes.materials").replace
local function upgrade(tier, gate, ...)
  local name = "bob-water-miner-" .. tier
  if installed(name, name) then replace(name, name, gate, ...) end
end
upgrade(1, nil, "electronic-circuit", "bob-basic-circuit-board", "pipe", "bob-copper-pipe")
upgrade(2, nil, "iron-gear-wheel", "bob-steel-gear-wheel")
upgrade(2, "bob-alloy-processing", "pipe", "bob-bronze-pipe")
upgrade(3, "bob-aluminium-processing", "steel-plate", "bob-aluminium-plate")
upgrade(3, "bob-cobalt-processing", "iron-gear-wheel", "bob-cobalt-steel-gear-wheel")
upgrade(3, nil, "pipe", "bob-plastic-pipe")
upgrade(4, "bob-brass-processing", "steel-plate", "bob-brass-alloy", "iron-gear-wheel", "bob-brass-gear-wheel", "pipe", "bob-brass-pipe")
