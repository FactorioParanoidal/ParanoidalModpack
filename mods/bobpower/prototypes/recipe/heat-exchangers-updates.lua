if not settings.startup["bobmods-power-steam"].value then return end
local steam = require("prototypes.steam-series")
require("prototypes.recipe.steam-materials").thermal(steam.exchangers)
