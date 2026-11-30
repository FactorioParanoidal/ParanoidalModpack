require("mo.data")
require("nane.data")
require("field.data")

local menu = require("menu-names")
data:extend{{type = "custom-input", name = menu.input, key_sequence = "ALT + N", action = "lua",
  enabled_while_spectating = true}}
