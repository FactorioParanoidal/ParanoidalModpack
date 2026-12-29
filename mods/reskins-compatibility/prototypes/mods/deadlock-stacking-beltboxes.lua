-- Copyright (c) 2024 Kirazy. See LICENSE in the project directory.
if not mods["deadlock-beltboxes-loaders"] then return end
local logistics = reskins.bobs and reskins.bobs.triggers.logistics
local root = "__deadlock-beltboxes-loaders__/graphics/icons/"

if not logistics or logistics.entities ~= false then
	local deadlock = require("__reskins-compatibility__.prototypes.functions.deadlock")
	local inputs = {
		base_entity_name = "underground-belt", mod = "compatibility", particles = { medium = 3, small = 2 },
		make_icons = false, make_remnants = false,
		tier_labels = not not reskins.lib.settings.get_value("reskins-bobs-do-belt-entity-tier-labeling"),
	}
	-- Keep the original keyed dispatch, including tier zero. The running
	-- belt is not reskinned, so no belt animation profiles are needed.
	local machines = {
		["basic-transport-belt-loader"] = 0, ["transport-belt-loader"] = 1,
		["fast-transport-belt-loader"] = 2, ["express-transport-belt-loader"] = 3,
		["turbo-transport-belt-loader"] = 4, ["ultimate-transport-belt-loader"] = 5,
		["basic-transport-belt-beltbox"] = 0, ["transport-belt-beltbox"] = 1,
		["fast-transport-belt-beltbox"] = 2, ["express-transport-belt-beltbox"] = 3,
		["turbo-transport-belt-beltbox"] = 4, ["ultimate-transport-belt-beltbox"] = 5,
	}
	local loader_stem, box_stem = root .. "mipmaps/loader-icon", root .. "mipmaps/beltbox-icon"
	for name, tier in pairs(machines) do
		local loader = name:sub(-7) == "-loader"
		inputs.type = loader and "loader-1x1" or "furnace"
		local entity = data.raw[inputs.type][name]
		if entity then
			inputs.tint = deadlock.machine_tint(tier)
			deadlock.machine(name, entity, tier, inputs, loader and loader_stem or box_stem, loader)
		end
	end
end

if logistics and logistics.technologies == false then return end
local stem = root .. "square/beltbox-icon-"
local technologies = {
	["basic-transport-belt-beltbox"] = 0, ["deadlock-stacking-1"] = 1, ["deadlock-stacking-2"] = 2,
	["deadlock-stacking-3"] = 3, ["deadlock-stacking-4"] = 4, ["deadlock-stacking-5"] = 5,
}
for name, tier in pairs(technologies) do
	if data.raw.technology[name] then
		-- The assignment normalizes the layers on the technology canvas.
		reskins.lib.icons.assign_deferrable_icon({
			name = name, type_name = "technology", icon_data = {
				{ icon = stem .. "base-128.png", icon_size = 128 },
				{ icon = stem .. "mask-128.png", icon_size = 128, tint = reskins.lib.tiers.get_belt_tint(tier) },
			},
		})
	end
end
