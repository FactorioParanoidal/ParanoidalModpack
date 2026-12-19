-- Public entry point for the data helpers and the legacy migration API.
-- Multiple functions used with permission from boblibrary per Bobmeister Nov 7 2024
-- https://discord.com/channels/351216213327609858/497860215010754560/1304116352017109013
yi = yi or {}
yi.lib = yi.lib or {}
local lib = yi.lib

if not data then
	lib.migration = require("__Yuoki__/lib/yi-migration")
	return
end

require("util")
lib.recipe = lib.recipe or {}
lib.item = lib.item or {}
lib.error = lib.error or {}
require("__Yuoki__/lib/yi-entries")
require("__Yuoki__/lib/yi-atomics")

-- Workaround for the turret direction images.
blank_sprite = {
	base_visualisation = {animation = {layers = {{
		filename = "__Yuoki__/graphics/blank.png", priority = "high",
		width = 1, height = 1, shift = {0, 0}, direction_count = 1,
		frame_count = 1, line_length = 1, axially_symmetrical = false,
	}}}},
}

-- Unspecified entries inherit the quality prototype's multiplier. The actual
-- heat producers get a speed-linked dictionary later, before defects are added.
function lib.get_quality_multiplier()
	return {}
end
yi_energy_usage_quality_multiplier = lib.get_quality_multiplier()
