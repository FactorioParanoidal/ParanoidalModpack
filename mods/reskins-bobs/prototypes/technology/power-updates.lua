-- Copyright (c) 2024 Kirazy. See LICENSE.
if not (reskins.bobs and reskins.bobs.triggers.power.technologies) then return end

local technologies = {
	["bob-steam-engine-1"] = { tier = 1, icon_name = "steam-engine", technology_icon_size = 128 },
}

if reskins.bobs.triggers.power.nuclear then
	local reactors = require("__reskins-bobs__.prototypes.functions.reactor-tiers")
	local second, third = reactors.fuels(reskins.lib.settings.get_value("bobmods-revamp-nuclear"))
	local function add(tier, tech, entity, fuel)
		technologies[tech] = {
			tier = tier, prog_tier = tier + 2, icon_name = "nuclear-power",
			tint = reskins.bobs.nuclear_reactor_index[entity].tint,
			icon_base = "nuclear-power-" .. fuel .. "-" .. reactors.materials[tier],
		}
	end
	add(1, "nuclear-power", "nuclear-reactor", "uranium")
	add(2, "bob-nuclear-power-2", "bob-nuclear-reactor-2", second)
	add(3, "bob-nuclear-power-3", "bob-nuclear-reactor-3", third)
end

reskins.internal.create_icons_from_list(technologies, {
	mod = "bobs", group = "power", type = "technology", technology_icon_size = 256,
})
