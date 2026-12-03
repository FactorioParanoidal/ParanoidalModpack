-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Petrochem owns thorium power. Keep its existing icon in the pack without Industries.
local triggers = reskins.angels and reskins.angels.triggers
local pack_petrochem = mods["zzzparanoidal"] and not mods["angelsindustries"]
if not (triggers and (triggers.industries.technologies or (pack_petrochem and triggers.petrochem.technologies))) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "angels",
	group = "industries",
	type = "technology",
	technology_icon_size = 256,
	flat_icon = true,
}

---@type CreateIconsFromListTable
local technologies = {
	-- Nuclear
	["angels-thorium-power"] = { subgroup = "nuclear" },
}

reskins.internal.create_icons_from_list(technologies, inputs)
