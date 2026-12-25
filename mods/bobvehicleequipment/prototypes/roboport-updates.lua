local p = require("prototypes.vehicle-parts")
require("__boblibrary__/portable-roboports").update(p, {
  masts = 4, chargers = 4, housing = 10,
  antennas = {4, 4, 4, 4}, antenna_housing = 5, pad_housing = 4,
  bearings = {[2] = 10, [3] = 10, [4] = 5},
})
