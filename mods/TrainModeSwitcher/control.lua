local tms = require("tms")

script.on_event(defines.events.on_lua_shortcut, tms.shortcut)
script.on_event(defines.events.on_player_selected_area, tms.select)
script.on_event(defines.events.on_player_alt_selected_area, tms.alt_select)
script.on_event("tms-toggle", tms.toggle)
