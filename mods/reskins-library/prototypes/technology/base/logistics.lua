-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library
--
-- See LICENSE in the project directory for license information.

local settings = reskins.lib.settings
if settings.is_feature_set_enabled("technologies", "reskins-bobs", "boblogistics") == false then return end

local custom = settings.get_value("reskins-lib-customize-tier-colors") == true
local prismatic = require("__reskins-library__.internal.prismatic-belts")
local technologies = {}
for tier = 0, 5 do
	if (tier == 0 or tier >= 4 or custom) and not prismatic(tier) then
		local name = tier == 1 and "logistics" or "logistics-" .. tier
		technologies[name] = { tier = tier, icon_name = "logistics", uses_belt_mask = true }
	end
end
reskins.internal.create_icons_from_list(technologies, {
	mod = "lib", group = "base", type = "technology", technology_icon_size = 256,
})
