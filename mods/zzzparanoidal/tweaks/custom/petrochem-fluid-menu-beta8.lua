-- After prior menu patches: petrochem/fluid recipe placement and icons only.
-- Explicit lists preserve all visible recipes; hidden recipes and gameplay stay untouched.
local layout = require("tweaks.custom.petrochem-fluid-menu-beta8-data")

require("tweaks.custom.recipe-menu-rows").themed("petrochem-fluid-menu-beta8", layout)
