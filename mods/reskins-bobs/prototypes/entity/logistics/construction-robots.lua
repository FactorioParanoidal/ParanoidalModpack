-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.logistics.entities) then return end

local robots = require("__reskins-bobs__.prototypes.functions.robot-graphics")
local tiers = {
	["construction-robot"] = { tier = 1, prog_tier = 2 },
	["bob-construction-robot-2"] = { tier = 2, prog_tier = 3 },
	["bob-construction-robot-3"] = { tier = 3, prog_tier = 4 },
	["bob-construction-robot-4"] = { tier = 4, prog_tier = 5 },
	["bob-construction-robot-5"] = { tier = 5, prog_tier = 6, fusion_robot_color = reskins.lib.settings.get_value("reskins-bobs-fusion-robot-color") },
}
robots.apply("construction-robot", tiers, robots.construction, 120, 2)
