local register = require("prototypes.buildings.refinery-series")

register({
  id = "gas-refinery-small", category = "angels-gas-refining", edge = 2, extension = 1.6,
  connectors = {
    {25, 29.875, -15.25}, {30, -35.25, -4.875}, {25, -69.75, -88.625}, {27, 56.375, -99.5},
  },
  model = "gas-refinery", priority = "extra-high", frame_count = 1,
  body = {width = 334, height = 553, x = 0, y = -48},
  shadow = {width = 508, height = 338, x = 43.5, y = 6.5},
  fire = {{-57.5, -152.5}, {49.5, -189.5}, {59, -69}, {-50, -62.5}},
  north = {-2, 0, 2}, south = {-2, 0, 2},
  inputs = {0}, outputs = {-2, 0, 2},
  tiers = {
    {order = "a[gas-refinery-small]-a", slots = 2, speed = 1.5, energy = "300kW", pollution = 1.8},
    {order = "a[gas-refinery-small]-b", slots = 2, speed = 2, energy = "350kW", pollution = 2.4},
    {order = "a[gas-refinery-small]-c", slots = 2, speed = 2.5, energy = "400kW", pollution = 3},
    {order = "a[gas-refinery-small]-d", slots = 2, speed = 3, energy = "425kW", pollution = 3.6},
  },
})
