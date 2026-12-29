-- Copyright (c) 2024 Kirazy. See LICENSE.
-- Freight, fluid wagons and locomotives share a progression. Artillery belongs
-- to Warfare and neither uses this setting nor shares the armoured tiers.
return function(kind, particles)
	local lib = reskins.lib
	if lib.settings.get_value("bobmods-logistics-trains") == false then return end
	local inputs = {
		type = kind, icon_name = kind, base_entity_name = kind, mod = "bobs", group = "logistics",
		particles = particles,
	}
	local standard, armoured = "bob-" .. kind, "bob-armoured-" .. kind
	local tiers = {
		[kind] = { tier = 1, prog_tier = 2 },
		[standard .. "-2"] = { tier = 2, prog_tier = 3 },
		[standard .. "-3"] = { tier = 3, prog_tier = 4 },
		[armoured] = { tier = 1, prog_tier = 3, shield = true },
		[armoured .. "-2"] = { tier = 2, prog_tier = 4, shield = true },
	}
	for name, map in pairs(tiers) do
		if data.raw[kind][name] then
			local tier = lib.tiers.get_tier(map)
			inputs.tint = lib.tiers.get_tint(tier)
			inputs.icon_extras = map.shield and lib.icons.get_symbol("shield", inputs.tint) or nil
			lib.setup_standard_entity(name, tier, inputs)
		end
	end
end
