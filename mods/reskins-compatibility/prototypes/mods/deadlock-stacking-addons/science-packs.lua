-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Compatibility
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not mods["deadlock-beltboxes-loaders"] then
	return
end
if mods["ScienceCostTweakerM"] then
	return
end
if not (reskins.bobs and reskins.bobs.triggers.technology.items) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "compatibility",
	group = "deadlock-stacking",
	subgroup = "science-packs",
	icon_name = "stacked-science-pack",
	flat_icon = true,
	tier_labels = false,
}

---@type data.IconData[]
local recipe_stack_icon_extras = {
	{
		icon = "__deadlock-beltboxes-loaders__/graphics/icons/square/arrow-d-64.png",
		icon_size = 64,
		scale = 0.25,
	},
}

---@type data.IconData[]
local recipe_unstack_icon_extras = {
	{
		icon = "__deadlock-beltboxes-loaders__/graphics/icons/square/arrow-u-64.png",
		icon_size = 64,
		scale = 0.25,
	},
}

---@type CreateIconsFromListTable
local science_packs = {
	["automation-science-pack"] = {},
	["logistic-science-pack"] = {},
	["chemical-science-pack"] = {},
	["production-science-pack"] = {},
	["utility-science-pack"] = {},
	["advanced-logistic-science-pack"] = {},
	["military-science-pack"] = {},
	["space-science-pack"] = {},
}

if reskins.lib.settings.get_value("bobmods-enemies-enablenewartifacts") == true then
	science_packs["alien-science-pack"] = {}
	science_packs["alien-science-pack-blue"] = {}
	science_packs["alien-science-pack-orange"] = {}
	science_packs["alien-science-pack-purple"] = {}
	science_packs["alien-science-pack-yellow"] = {}
	science_packs["alien-science-pack-green"] = {}
	science_packs["alien-science-pack-red"] = {}
	science_packs["science-pack-gold"] = {}
end

if reskins.lib.settings.get_value("bobmods-tech-colorupdate") == true then
	if reskins.lib.settings.get_value("reskins-lib-customize-tier-colors") == true then
		science_packs["automation-science-pack"] = { tier = 1 }
		science_packs["logistic-science-pack"] = { tier = 2 }
		science_packs["chemical-science-pack"] = { tier = 3 }
		science_packs["production-science-pack"] = { tier = 4 }
		science_packs["utility-science-pack"] = { tier = 5 }
	else
		science_packs["automation-science-pack"] = { image = "stacked-utility-science-pack" }
		science_packs["logistic-science-pack"] = { image = "stacked-automation-science-pack" }
		science_packs["chemical-science-pack"] = {}
		science_packs["production-science-pack"] = {}
		science_packs["utility-science-pack"] = { image = "stacked-logistic-science-pack" }
	end
end

if reskins.lib.settings.get_value("bobmods-burnerphase") == true then
	science_packs["steam-science-pack"] = {}
end

---@type CreateIconsFromListTable
local stacking_items = {}

local function entry(name, map, arrows)
	local result = { type = arrows and "recipe" or nil, icon_extras = arrows }
	if map.tier then
		result.tier, result.flat_icon = map.tier, false
	else
		result.image = map.image or ("stacked-" .. name)
	end
	return result
end

for name, map in pairs(science_packs) do
	local item_name = "deadlock-stack-" .. name
	if data.raw.item[item_name] then
		stacking_items[item_name] = entry(name, map)
		stacking_items["deadlock-stacks-stack-" .. name] = entry(name, map, recipe_stack_icon_extras)
		stacking_items["deadlock-stacks-unstack-" .. name] = entry(name, map, recipe_unstack_icon_extras)
	end
end

reskins.internal.create_icons_from_list(stacking_items, inputs)
