-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

if not (mods["extendedangels"] and reskins.angels and reskins.angels.triggers.smelting.items) then return end
local pictures = require("__reskins-compatibility__.prototypes.functions.metal-pictures")
local name = "angels-powder-tungsten-carbide"
local image = "powder-tungsten-carbide"
local list = { [name] = { image = image } }
for i = 1, 3 do
	list["angels-tungsten-carbide-smelting-" .. i] = {
		type = "recipe", image = image, icon_extras = reskins.angels.num_tier(i, "smelting"),
	}
end
reskins.internal.create_icons_from_list(list, {
	mod = "compatibility", group = "extendedangels", subgroup = "powders/tungsten-carbide",
	make_icon_pictures = false, flat_icon = true,
})
pictures(name, "extendedangels", "tungsten-carbide")
