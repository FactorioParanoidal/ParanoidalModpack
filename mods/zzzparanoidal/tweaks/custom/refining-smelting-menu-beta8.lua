-- After previous menu patches: refining/smelting recipe placement and icons only.
-- Explicit lists preserve all visible recipes; hidden recipes and gameplay stay untouched.
local layout = require("tweaks.custom.refining-smelting-menu-beta8-data")

require("tweaks.custom.recipe-menu-rows").themed("refining-smelting-menu-beta8", layout)
