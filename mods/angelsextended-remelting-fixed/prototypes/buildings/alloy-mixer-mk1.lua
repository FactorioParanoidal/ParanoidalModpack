local create = require("prototypes.buildings.alloy-mixer")
create(1, {
  order = "a", tint = "595959", speed = 1, power = "150kW", pollution = 1.8,
  bill = {
    { "steel-plate", 15 }, { "bob-basic-circuit-board", 5 }, { "stone-brick", 25 },
    { "bob-steel-gear-wheel", 9 }, { "pipe", 12 },
  },
})
