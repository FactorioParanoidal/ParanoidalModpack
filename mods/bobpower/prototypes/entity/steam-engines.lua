if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
steam.generators(steam.engines, 0, {[2] = 500, [3] = 600, [4] = 700, [5] = 800})
