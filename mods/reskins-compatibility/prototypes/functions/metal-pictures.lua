-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local metals = require("__reskins-library__.internal.metal-pictures")
return function(name, group, material, ingot)
	local item = data.raw.item[name]
	if not item then return end
	local root = "__reskins-compatibility__/graphics/icons/" .. group .. "/"
	local folder, prefix = "powders/", "powder-"
	if ingot then folder, prefix = "ingots/", "ingot-" end
	local stem = root .. folder .. material .. "/" .. prefix .. material
	item.pictures = metals.pictures(stem, ingot)
end
