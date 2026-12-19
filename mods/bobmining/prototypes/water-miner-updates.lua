if not (settings.startup["bobmods-mining-waterminers"].value and data.raw["resource-category"].water) then return end
local replace = require("prototypes.materials").replace
replace("bob-water-miner-1", nil, nil, "electronic-circuit", "bob-basic-circuit-board", "pipe", "bob-copper-pipe")
replace("bob-water-miner-2", nil, nil, "iron-gear-wheel", "bob-steel-gear-wheel")
replace("bob-water-miner-2", "bob-water-miner-2", "bob-alloy-processing", "pipe", "bob-bronze-pipe")
replace("bob-water-miner-3", "bob-water-miner-3", "bob-aluminium-processing", "steel-plate", "bob-aluminium-plate")
replace("bob-water-miner-3", "bob-water-miner-3", "bob-cobalt-processing", "iron-gear-wheel", "bob-cobalt-steel-gear-wheel")
replace("bob-water-miner-3", nil, nil, "pipe", "bob-plastic-pipe")
replace("bob-water-miner-4", "bob-water-miner-4", "bob-brass-processing",
  "steel-plate", "bob-brass-alloy", "iron-gear-wheel", "bob-brass-gear-wheel", "pipe", "bob-brass-pipe")
