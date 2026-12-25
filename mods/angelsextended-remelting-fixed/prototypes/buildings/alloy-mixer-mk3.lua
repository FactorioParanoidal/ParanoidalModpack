local create = require("prototypes.buildings.alloy-mixer")
create(3, {
  order = "c", tint = "cc2929", speed = 2, power = "250kW", pollution = 3,
  bill = {
    { "bob-aluminium-plate", 20 }, { "advanced-circuit", 5 }, { "angels-concrete-brick", 25 },
    { "bob-brass-gear-wheel", 9 }, { "bob-brass-pipe", 12 },
  },
})
