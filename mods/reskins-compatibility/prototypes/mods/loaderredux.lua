-- Copyright (c) 2024 Kirazy. See LICENSE.
if not mods["LoaderRedux"] or mods["vanilla-loaders-hd"] then return end
local loaders = require("__reskins-compatibility__.prototypes.functions.loader-family")
loaders("loaderredux", { "loader", "fast-loader", "express-loader", "purple-loader", "green-loader" }, 1, 2,
	function(direction, tint)
		local mask = direction.sheets and direction.sheets[2]
		if mask then mask.tint = tint end
	end)
