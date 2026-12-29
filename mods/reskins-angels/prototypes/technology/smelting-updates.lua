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
	flat_icon = true,
}

---@type CreateIconsFromListTable
local technologies = {}

-- Alloy technologies are supplied later than the base metal families.
local function casting(material, count, art)
	local prefix = "angels-" .. material .. "-smelting-"
	local image = "casting-" .. (art or material) .. "-technology-icon"
	for tier = 1, count do
		local name = prefix .. tier
		if data.raw.technology[name] then technologies[name] = { subgroup = "casting", image = image } end
	end
end

casting("brass", 3)
casting("nitinol", 1)
casting("gunmetal", 1)
casting("invar", 1)
casting("cobalt-steel", 1, "cobalt")
casting("bronze", 3)
casting("tungsten", 3)
for tier = 1, 3 do
	technologies["angels-alloys-smelting-" .. tier] = { subgroup = "casting", image = "casting-alloy-" .. tier .. "-technology-icon" }
end

reskins.internal.create_icons_from_list(technologies, inputs)
