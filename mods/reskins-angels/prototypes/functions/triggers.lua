-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

local triggers = reskins.internal.feature_triggers("reskins-angels", {
	bioprocessing = "angelsbioprocessing", exploration = "angelsexploration",
	industries = "angelsindustries", petrochem = "angelspetrochem",
	refining = "angelsrefining", smelting = "angelssmelting",
	mobility = "angelsaddons-mobility", storage = "angelsaddons-storage",
})
triggers.smelting.pipes_use_material_colors = false
triggers.mobility.pipes_material_colors = false
triggers.mad_clowns = {
	is_active = not not (mods["paranoidal-clowns"] or mods["Clowns-AngelBob-Nuclear"] or mods["Clowns-Extended-Minerals"]
		or mods["Clowns-Nuclear"] or mods["Clowns-Processing"] or mods["Clowns-Science"]),
}
triggers.use_angels_components = angelsmods and angelsmods.industries and angelsmods.industries.components
triggers.use_angels_plates = not mods["bobplates"]
return triggers
