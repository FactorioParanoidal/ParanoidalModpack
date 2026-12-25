local create = require("prototypes.buildings.alloy-mixer")
create(2, {
  order = "b", tint = "2957cc", speed = 1.5, power = "200kW", pollution = 2.4,
  bill = {
    { "steel-plate", 25 }, { "electronic-circuit", 5 }, { "angels-clay-brick", 25 },
    { "bob-steel-gear-wheel", 9 }, { "bob-steel-pipe", 12 },
  },
})
