-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

local sprites = {}
for i, label in ipairs(require("__reskins-library__.internal.label-styles")) do
	sprites[i] = {
		type = "sprite", name = "reskins-lib-" .. label .. "-tier-label",
		filename = "__reskins-library__/graphics/icons/sprites/tier-labels/icon-" .. label .. ".png",
		flags = { "gui-icon" }, size = 40, mipmap_count = 2,
	}
end
data:extend(sprites)
