-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.petrochem.items) then
	return
end

---@type DeferrableIconDatum
local deferrable_icon = {
	name = "sulfur",
	type_name = "item",
	icon_datum = {
		icon = "__base__/graphics/icons/sulfur.png",
		icon_size = 64,
		scale = 0.5,
	},
}

reskins.lib.icons.assign_deferrable_icon(deferrable_icon)

-- Replace only the existing sulphur slot, after the item assignment.
local function replace_layer(name, index, x)
	local recipe = data.raw.recipe[name]
	local layers = recipe and recipe.icons
	if layers and layers[index] then
		layers[index] = {
			icon = deferrable_icon.icon_datum.icon,
			icon_size = 64, scale = 0.16, shift = { x, 12 },
		}
	end
end

replace_layer("solid-sulfur", 5, -11.5)
replace_layer("yellow-waste-water-purification", 12, 0)
