-- Copyright (c) 2024 Kirazy. See LICENSE.md.
local lib = reskins.lib
return function(group, names, first_tier, icon_layers, paint)
	if reskins.bobs and reskins.bobs.triggers.logistics.entities == false then return end
	local loaders = data.raw.loader
	if not loaders then return end
	local labels = lib.settings.get_value("reskins-bobs-do-belt-entity-tier-labeling") == true
	for i, name in ipairs(names) do
		local entity = loaders[name]
		if entity then
			local tier = first_tier + i - 1
			local tint = lib.tiers.get_belt_tint(tier)
			lib.setup_standard_entity(name, tier, {
				type = "loader", icon_name = "loader", base_entity_name = "splitter", mod = "compatibility",
				group = group, particles = { medium = 1, big = 4 }, make_remnants = false,
				tint = tint, tier_labels = labels, icon_layers = icon_layers,
			})
			-- A loader can inherit its structure by reference. Keep the running
			-- belt and other directional fields under the original mod's control.
			if entity.structure then
				local structure = util.copy(entity.structure)
				if structure.direction_in then paint(structure.direction_in, tint, nil) end
				if structure.direction_out then paint(structure.direction_out, tint, 192) end
				entity.structure = structure
			end
		end
	end
end
