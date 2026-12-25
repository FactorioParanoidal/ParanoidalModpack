-- The first nuclear tier uses the second heat network. The base reactor
-- keeps its own fuel categories, connector definitions and working temperature.
local pipes = require('prototypes.heat-series')
return {
  {name = 'nuclear-reactor', technology = 'nuclear-power', pipe = pipes[2], power = '54MW', transfer = '20GW', suffix = ''},
  {name = 'bob-nuclear-reactor-2', technology = 'bob-nuclear-power-2', pipe = pipes[3], power = '72MW', transfer = '40GW', suffix = '-2', health = 750, time = 12},
  {name = 'bob-nuclear-reactor-3', technology = 'bob-nuclear-power-3', pipe = pipes[4], power = '90MW', transfer = '80GW', suffix = '-3', health = 1000, time = 16},
}
