-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.refining.items) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "angels",
	group = "refining",
	make_icon_pictures = false,
	flat_icon = true,
}

---@type CreateIconsFromListTable
local intermediates = {
	----------------------------------------------------------------------------------------------------
	-- Intermediates
	----------------------------------------------------------------------------------------------------
	-- Miscellaneous
	["angels-solid-limestone"] = { subgroup = "intermediates", image = "solid-limestone" },
	["angels-slag"] = { subgroup = "intermediates", image = "slag" },
}

-- Check if we're using Angel's material colors
if mods["bobwarfare"] and mods["bobplates"] and reskins.lib.settings.get_value("reskins-angels-use-angels-material-colors") then
	intermediates["heavy-armor-2"] = { type = "armor", group = "smelting", subgroup = "armor" }
end

reskins.internal.create_icons_from_list(intermediates, inputs)

-- The numeral is the position in the progression even if a recipe is absent.
---@type { [string]: IconSources }
local recipe_icon_source_map = {}
for tier, name in ipairs({
	"angels-water-heavy-mud", "angels-water-concentrated-mud", "angels-water-light-mud",
	"angels-water-thin-mud", "angels-water-saline",
}) do
	if data.raw.recipe[name] then
		recipe_icon_source_map[name] = {
			{ name = name, type_name = "fluid" },
			{ icon_data = reskins.angels.num_tier(tier, "refining") },
		}
	end
end

reskins.lib.icons.create_and_assign_combined_icons_from_sources_to_recipe(recipe_icon_source_map)
