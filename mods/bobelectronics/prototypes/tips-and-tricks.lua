-- Retain Base's splitter blueprint, timings and 2.1 widget contracts.
local tip = data.raw["tips-and-tricks-item"].splitters
local simulation = tip and tip.simulation
if simulation and type(simulation.init) == "string" then
  simulation.init = simulation.init:gsub('local technology = "electronics"', 'local technology = "bob-electronics"', 1)
end
