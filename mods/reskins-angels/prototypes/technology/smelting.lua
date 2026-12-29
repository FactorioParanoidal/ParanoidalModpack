-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.smelting.technologies) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "angels",
	group = "smelting",
	type = "technology",
	technology_icon_size = 256,
}

---@type CreateIconsFromListTable
local technologies = {
	-- Metallurgy
	["angels-metallurgy-1"] = { tier = 1, icon_name = "metallurgy" },
	["angels-metallurgy-2"] = { tier = 2, icon_name = "metallurgy" },
	["angels-metallurgy-3"] = { tier = 3, icon_name = "metallurgy" },
	["angels-metallurgy-4"] = { tier = 4, icon_name = "metallurgy" },
	["angels-metallurgy-5"] = { tier = 5, icon_name = "metallurgy" },

	-- Strand Casting
	["angels-strand-casting-1"] = { tier = 1, prog_tier = 2, icon_name = "strand-casting" },
	["angels-strand-casting-2"] = { tier = 2, prog_tier = 3, icon_name = "strand-casting" },
	["angels-strand-casting-3"] = { tier = 3, prog_tier = 4, icon_name = "strand-casting" },
	["angels-strand-casting-4"] = { tier = 4, prog_tier = 5, icon_name = "strand-casting" },

	-- Ore Processing
	["angels-ore-processing-1"] = { tier = 1, prog_tier = 2, icon_name = "ore-processing-machine" },
	["angels-ore-processing-2"] = { tier = 1, prog_tier = 3, icon_name = "pellet-press" },
	["angels-ore-processing-3"] = { tier = 2, prog_tier = 4, icon_name = "pellet-press" },
	["angels-ore-processing-4"] = { tier = 3, prog_tier = 5, icon_name = "pellet-press" },
	["angels-ore-processing-5"] = { tier = 4, prog_tier = 6, icon_name = "pellet-press" },

	["angels-solder-smelting-basic"] = { subgroup = "casting", flat_icon = true, image = "casting-solder-technology-icon" },
}

-- Tier 1 always depicts casting. Only the split families have separate
-- casting and smelting research at tiers 2 and 3.
local function metal(material, casting_only)
	local prefix = "angels-" .. material
	local casting = "casting-" .. material .. "-technology-icon"
	local smelting = not casting_only and "smelting-" .. material .. "-technology-icon"
	for tier = 1, 3 do
		local name = prefix .. "-smelting-" .. tier
		if tier == 1 or casting_only then
			technologies[name] = { subgroup = "casting", flat_icon = true, image = casting }
		else
			technologies[name] = { subgroup = "smelting", flat_icon = true, image = smelting }
			technologies[prefix .. "-casting-" .. tier] = { subgroup = "casting", flat_icon = true, image = casting }
		end
	end
end

metal("copper")
metal("iron")
metal("lead")
metal("nickel")
metal("silicon")
metal("solder", true)
metal("tin")
metal("aluminium")
metal("cobalt")
metal("gold")
metal("glass", true)
metal("manganese")
metal("silver")
metal("steel", true)
metal("zinc")
metal("chrome")
metal("platinum")
metal("titanium")

-- Special vanilla only overrides II–V. An early oven still keeps I.
local early = angelsmods.trigger.early_sintering_oven
local special = angelsmods.functions.is_special_vanilla()
if early then
	technologies["angels-powder-metallurgy-1"] = { tier = 1, prog_tier = 1, icon_name = "powder-metallurgy", defer_to_data_updates = true }
end
for level = 2, 5 do
	local alternate = special or (not early and level <= 3)
	technologies["angels-powder-metallurgy-" .. level] = {
		tier = early and not special and level or level - 1,
		prog_tier = level,
		icon_name = alternate and "powder-metallurgy-special-vanilla" or "powder-metallurgy",
		defer_to_data_updates = true,
	}
end

-- Check if we're using Angel's material colors
if reskins.lib.settings.get_value("reskins-angels-use-angels-material-colors") then
	technologies["bob-armor-making-4"] = { subgroup = "armor", flat_icon = true }
	technologies["bob-power-armor-4"] = { subgroup = "armor", flat_icon = true }
	technologies["bob-power-armor-5"] = { subgroup = "armor", flat_icon = true }
end

require("__reskins-library__.internal.angels-research").apply(inputs.group, technologies)
reskins.internal.create_icons_from_list(technologies, inputs)
