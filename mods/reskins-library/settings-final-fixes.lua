-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

-- Do not append our defaults to unrelated settings that merely mention a suite mod.
local scopes = { lib = true, bobs = true, angels = true, compatibility = true }
for name, setting in pairs(data.raw["bool-setting"]) do
	if scopes[name:match("^reskins%-([^-]+)%-")] then
		setting.localised_description = reskins.lib.concatenate_setting_description(setting)
	end
end
