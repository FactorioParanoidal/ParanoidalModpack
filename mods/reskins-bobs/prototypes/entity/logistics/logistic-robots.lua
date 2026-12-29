-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.logistics.entities) then return end

local robots = require("__reskins-bobs__.prototypes.functions.robot-graphics")
local tiers = {
	["logistic-robot"] = { tier = 1, prog_tier = 2 },
	["bob-logistic-robot-2"] = { tier = 2, prog_tier = 3 },
	["bob-logistic-robot-3"] = { tier = 3, prog_tier = 4 },
	["bob-logistic-robot-4"] = { tier = 4, prog_tier = 5 },
	["bob-logistic-robot-5"] = { tier = 5, prog_tier = 6, fusion_robot_color = reskins.lib.settings.get_value("reskins-bobs-fusion-robot-color") },
}
robots.apply("logistic-robot", tiers, robots.logistic, 116, 1)
