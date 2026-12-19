-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility. See LICENSE.md for license information.

if not (reskins.angels and reskins.angels.triggers.mad_clowns.is_active) then return end
local merged = mods["paranoidal-clowns"] ~= nil
local packed = merged and mods["zzzparanoidal"]
local pictures = require("__reskins-compatibility__.prototypes.functions.metal-pictures")
local items = {}
local function item_id(stem) return merged and "clowns-" .. stem or stem end

-- The pack's Beta 8 mappings match the incoming Clowns icons exactly, except
-- for plates where they expect the Reskins layer. Do not preempt that pass.
for _, material in ipairs({ "depleted-uranium", "magnesium", "osmium" }) do
	-- The pack redirects the archived osmium plate during its final atlas pass.
	if material ~= "osmium" or mods["zzzparanoidal"] then
		items["clowns-plate-" .. material] = { subgroup = "plates" }
	end
	if not packed then
		items[item_id("processed-" .. material)] = { subgroup = "processed-ores", image = "processed-" .. material }
		items[item_id("pellet-" .. material)] = { subgroup = "pellets", image = "pellet-" .. material }
	end
end

local magnesium = item_id("ingot-magnesium")
local molten = merged and "clowns-liquid-molten-magnesium" or "angels-liquid-molten-magnesium"
items[molten] = { type = "fluid", subgroup = "liquid-material", image = "liquid-molten-magnesium" }
local powders = {
	[item_id("powder-depleted-uranium")] = "depleted-uranium",
	[item_id("casting-powder-depleted-uranium")] = "depleted-uranium-mixture",
	[item_id("powder-osmium")] = "osmium",
	[item_id("casting-powder-osmium")] = "osmium-mixture",
}
if not packed then
	items[magnesium] = { subgroup = "ingots/magnesium", image = "ingot-magnesium" }
	for name, material in pairs(powders) do
		items[name] = { subgroup = "powders/" .. material, image = "powder-" .. material }
	end
	for tier = 1, (merged and 4 or 2) do
		items[item_id("casting-powder-depleted-uranium-" .. tier)] = {
			type = "recipe", subgroup = "powders/depleted-uranium-mixture", image = "powder-depleted-uranium-mixture",
			icon_extras = reskins.angels.num_tier(tier, "smelting"),
		}
	end
	items[item_id("magnesium-pellet-smelting")] = { type = "recipe", subgroup = "ingots/magnesium", image = "ingot-magnesium" }
	items[merged and "angels-pellet-magnesium-titanium-smelting" or "pellet-magnesium-titanium-smelting"] = {
		type = "recipe", mod = "angels", group = "smelting", subgroup = "ingots/titanium", image = "ingot-titanium",
		icon_extras = reskins.angels.num_tier(3, "smelting"),
	}
end
reskins.internal.create_icons_from_list(items, {
	mod = "compatibility", group = "mad-clowns", make_icon_pictures = false, flat_icon = true,
})

if reskins.lib.settings.get_value("reskins-angels-use-item-variations") then
	pictures(magnesium, "mad-clowns", "magnesium", true)
end
for name, material in pairs(powders) do pictures(name, "mad-clowns", material) end
