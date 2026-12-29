-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.petrochem.items) then
	return
end

---@type CreateIconsFromListInputs
local inputs = {
	mod = "angels",
	group = "industries",
	make_icon_pictures = false,
	flat_icon = true,
}

-- Check to see if reskinning needs to be done.
if not mods["angelspetrochem"] then
	return
end

---@type CreateIconsFromListTable
local intermediates = {}

-- Stock fuel lights and tinted isotope lights are separate ground layers.
local function nuclear(name, image, light)
	if not data.raw.item[name] then return end
	local layer = light and reskins.lib.sprites.get_sprite_light_layer(light) or {
		filename = "__reskins-angels__/graphics/icons/industries/nuclear/" .. (image or name) .. ".png",
		flags = { "icon" }, size = 64, mipmap_count = 4, scale = 0.5,
		tint = { r = 0.3, g = 0.3, b = 0.3, a = 0.3 },
		draw_as_light = true, blend_mode = "additive",
	}
	intermediates[name] = {
		image = image, subgroup = "nuclear", make_icon_pictures = true,
		icon_picture_extras = { layer },
	}
end

nuclear("angels-deuterium-fuel-cell", nil, "fuel-cell")
nuclear("angels-mixed-oxide-cell", "AMOX-cell", "fuel-cell")
nuclear("angels-thorium-fuel-cell", nil, "fuel-cell")
nuclear("angels-uranium-fuel-cell", nil, "fuel-cell")
nuclear("uranium-fuel-cell", nil, "fuel-cell")
nuclear("angels-nuclear-fuel", nil, "fuel")
nuclear("angels-nuclear-fuel-2", nil, "fuel")

nuclear("angels-americium-241", "americium-241")
nuclear("angels-curium-245", "curium-245")
nuclear("angels-neptunium-240", "neptunium-240")
nuclear("bob-plutonium-239", "plutonium-240")
nuclear("bob-thorium-232", "thorium-232")
nuclear("angels-uranium-234", "uranium-234")
nuclear("uranium-235")

reskins.internal.create_icons_from_list(intermediates, inputs)
