local pixel_art = data.raw["mod-data"] and data.raw["mod-data"]["ppa-pixel-requests"]
if not pixel_art then return end
pixel_art.data.items = true

-- The script displays the full stock and its quality. The engine's second
-- icon would show just the physical buffer, directly behind the counter.
local contains = require("util").contains_value
local variants = require "scripts.variants"
for _, name in ipairs(variants.names) do
	local kind = variants.variants[name].logistic_mode and "logistic-container" or "container"
	local unit = data.raw[kind][name]
	if unit and not contains(unit.flags, "hide-alt-info") then
		unit.flags[#unit.flags + 1] = "hide-alt-info"
	end
end
