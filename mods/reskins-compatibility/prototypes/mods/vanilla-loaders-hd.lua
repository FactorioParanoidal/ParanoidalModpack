-- Copyright (c) 2024 Kirazy. See LICENSE.
if not mods["vanilla-loaders-hd"] then return end
local loaders = require("__reskins-compatibility__.prototypes.functions.loader-family")
local root = "__reskins-compatibility__/graphics/entity/vanilla-loaders-hd/loader/loader-structure-"
local shadow = "__vanilla-loaders-hd__/graphics/entity/loader/loader-structure-shadow.png"

local function paint(direction, tint, y)
	local function sheet(filename)
		return { filename = filename, priority = "extra-high", width = 212, height = 192, y = y, scale = 0.5 }
	end
	local mask, light, cast = sheet(root .. "mask.png"), sheet(root .. "highlights.png"), sheet(shadow)
	mask.tint, light.blend_mode, cast.draw_as_shadow = tint, "additive", true
	direction.sheets = { sheet(root .. "base.png"), mask, light, cast }
end

loaders("vanilla-loaders-hd", {
	"bob-basic-loader", "loader", "fast-loader", "express-loader", "bob-turbo-loader", "bob-ultimate-loader",
}, 0, nil, paint)
