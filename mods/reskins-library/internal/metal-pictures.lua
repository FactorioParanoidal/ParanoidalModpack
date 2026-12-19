-- Copyright (c) 2024 Kirazy. See LICENSE.md.
-- Ingots start with the unnumbered icon; powder variations start at 1.
local metals = {}

function metals.pictures(stem, ingot, replacements)
	local pictures = {}
	for i = (ingot and 0 or 1), (ingot and 8 or 6) do
		local file = stem .. (i == 0 and "" or "-" .. i) .. ".png"
		pictures[#pictures + 1] = {
			filename = replacements and replacements[file] or file,
			flags = { "icon" }, size = 64, mipmap_count = 4, scale = 0.5,
		}
	end
	return pictures
end

function metals.angels_ingots(prefix, replacements)
	local root = "__reskins-angels__/graphics/icons/smelting/ingots/"
	for _, material in ipairs({
		"aluminium", "chrome", "cobalt", "copper", "gold", "iron", "steel", "lead",
		"manganese", "nickel", "platinum", "silicon", "silver", "tin", "titanium", "zinc",
	}) do
		local item = data.raw.item[prefix .. material]
		if item then
			item.pictures = metals.pictures(root .. material .. "/ingot-" .. material, true, replacements)
		end
	end
end

return metals
