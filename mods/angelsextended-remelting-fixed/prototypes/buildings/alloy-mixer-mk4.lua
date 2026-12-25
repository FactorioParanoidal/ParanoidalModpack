local create = require("prototypes.buildings.alloy-mixer")
create(4, {
  order = "d", tint = "ccae29", speed = 3, power = "250kW", pollution = 3.6,
  bill = {
    { "bob-titanium-plate", 20 }, { "processing-unit", 5 }, { "angels-reinforced-concrete-brick", 25 },
    { "bob-titanium-gear-wheel", 9 }, { "bob-titanium-pipe", 12 },
  },
})
