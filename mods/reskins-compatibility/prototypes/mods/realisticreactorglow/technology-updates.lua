-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

local power = reskins.bobs and reskins.bobs.triggers.power
if not (mods["RealisticReactorGlow"] and power and power.technologies and power.nuclear) then return end
local index = reskins.bobs.nuclear_reactor_index or {}
local color = reskins.lib.settings.get_value("RealisticReactorGlow-cyan") and "_cyan" or ""
local technologies = {}
for tier, material in ipairs({ "aluminum-invar", "silver-titanium", "gold-copper" }) do
	local reactor = tier == 1 and "nuclear-reactor" or "bob-nuclear-reactor-" .. tier
	local tech = tier == 1 and "nuclear-power" or "bob-nuclear-power-" .. tier
	-- A nil tint in an existing row means use the normal tier colour.
	if index[reactor] and data.raw.technology[tech] then
		technologies[tech] = {
			tier = tier, prog_tier = tier + 2, tint = index[reactor].tint,
			icon_base = "nuclear-power-" .. material .. "-color" .. color,
		}
	end
end
if next(technologies) then
	reskins.internal.create_icons_from_list(technologies, {
		mod = "compatibility", group = "realisticreactorglow", type = "technology",
		technology_icon_size = 256, icon_name = "nuclear-power",
	})
end
