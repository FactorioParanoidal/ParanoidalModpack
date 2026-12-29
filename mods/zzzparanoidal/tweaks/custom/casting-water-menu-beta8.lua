-- After prior menu patches: casting/water recipe placement and icons only.
-- Explicit lists preserve all visible recipes; hidden recipes and gameplay stay untouched.
local layout = require("tweaks.custom.casting-water-menu-beta8-data")
local pipe_graphics = require("tweaks.custom.pipe-graphics")

require("tweaks.custom.recipe-menu-rows").themed("casting-water-menu-beta8", layout, pipe_graphics.icon_available)
