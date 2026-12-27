local register = require("prototypes.buildings.refinery-series")

register({
  id = "gas-refinery", category = "angels-advanced-gas-refining", edge = 3, extension = 2.2,
  connectors = {
    {25, 60.875, -36.25}, {26, -21.5, 12.75}, {25, -104, -114.875}, {27, 42.25, -148.75},
  },
  model = "advanced-gas-refinery", priority = "high",
  body = {width = 462, height = 657, x = 0, y = -42},
  shadow = {width = 655, height = 454, x = 48.5, y = 9.5, vertical = true},
  fire = {{-89, -136.5}, {34.5, -207.5}, {90.5, -94}, {-16, -35}},
  north = {-1, 3}, south = {-3, -1, 1},
  inputs = {-1, 1}, outputs = {-3, -1, 1, 3},
  tiers = {
    {order = "b[gas-refinery]-a", slots = 2, speed = 1, energy = "400kW", pollution = 3.6},
    {order = "b[gas-refinery]-b", slots = 2, speed = 1.5, energy = "450kW", pollution = 4.8},
    {order = "b[gas-refinery]-c", slots = 2, speed = 2, energy = "500kW", pollution = 6},
    {order = "b[gas-refinery]-d", slots = 2, speed = 2.5, energy = "600kW", pollution = 7.2},
  },
})
