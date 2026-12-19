-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

if not (mods["extendedangels"] and reskins.angels and reskins.angels.triggers.storage.technologies) then return end
local technologies = {}
for _, name in ipairs({ "angels-logistic-warehouses", "angels-warehouses" }) do
	for tier = 2, 4 do technologies[name .. "-" .. tier] = { image = name } end
end
reskins.internal.create_icons_from_list(technologies, {
	mod = "angels", group = "addons-storage", subgroup = "warehouses",
	type = "technology", technology_icon_size = 256, flat_icon = true,
})
