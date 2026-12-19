-- Only vehicles actually handled by drift replace the engine's stop effect.
local vehicles = require("vehicles")
for name, car in pairs(data.raw.car) do
	if vehicles.tracked(name) and not vehicles.tank(name) then
		car.stop_trigger = nil
	end
end
