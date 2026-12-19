-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
local plates = reskins.bobs and reskins.bobs.triggers.plates
if not plates or not (plates.items or plates.technologies) then
	return
end

-- Battery
local inputs = {
	mod = "bobs",
	group = "plates",
	icon_name = "battery",
	technology_icon_size = 256,
	tier_labels = false,
	make_icon_pictures = false,
}

-- Setup input defaults
reskins.lib.set_inputs_defaults(inputs)

-- Batteries
local batteries = {
	["battery"] = { tier = 1, prog_tier = 2, technology = "battery", tint = "ff781f" },
}

if reskins.lib.version.is_same_or_newer(mods["boblibrary"], "2.1.0") then
	batteries["bob-battery-2"] = { tier = 2, prog_tier = 3, technology = "bob-battery-2", tint = "41ffdd" }
	batteries["bob-battery-3"] = { tier = 3, prog_tier = 4, technology = "bob-battery-3", tint = "3dff40" }
else
	batteries["bob-lithium-ion-battery"] = { tier = 2, prog_tier = 3, technology = "battery-2", tint = "41ffdd" }
	batteries["bob-silver-zinc-battery"] = { tier = 3, prog_tier = 4, technology = "battery-3", tint = "3dff40" }
end

for name, map in pairs(batteries) do
	local item = plates.items and data.raw.item[name]
	local technology = plates.technologies and data.raw.technology[map.technology]
	if not (item or technology) then goto continue end

	local tier = reskins.lib.tiers.get_tier(map)
	if reskins.lib.settings.get_value("bobmods-colorupdate") then
		inputs.tint = reskins.lib.tiers.get_tint(tier)
	else
		inputs.tint = util.color(map.tint)
	end

	if item then
		local recipe = data.raw.recipe[name]
		if recipe then
			recipe.crafting_machine_tint = recipe.crafting_machine_tint or {}
			recipe.crafting_machine_tint.primary = inputs.tint
		end
		reskins.lib.construct_icon(name, tier, inputs)
	end

	if technology then
		reskins.lib.construct_technology_icon(map.technology, inputs)
	end

	::continue::
end
