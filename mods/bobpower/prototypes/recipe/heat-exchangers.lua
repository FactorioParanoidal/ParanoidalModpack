if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
require("prototypes.recipe.steam-bills").thermal(steam.exchangers)
