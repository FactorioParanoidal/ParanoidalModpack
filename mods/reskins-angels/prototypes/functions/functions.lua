-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods. See LICENSE.md for license information.

reskins.angels = reskins.angels or {}
reskins.angels.directory = "__reskins-angels__"
reskins.angels.constants = {
	recipe_corner_shift = { -10, -10 },
	recipe_corner_scale = 0.4375,
}

---Build a fresh integer badge. Angel's helper positions it for a complete
---recipe; Reskins instead needs the layers before scaling and placement.
---@param tier integer
---@param mod string
---@return data.IconData[]
function reskins.angels.num_tier(tier, mod)
	local group = angelsmods and angelsmods[mod]
	local tint = util.get_color_with_alpha(group and group.number_tint or util.color("#000000"), 1)
	local functions = angelsmods and angelsmods.functions
	local number = functions and functions.add_number_icon_layer
	if type(number) == "function" then
		local layers = number({}, tier, tint)
		for _, layer in ipairs(layers) do layer.scale, layer.shift = nil, nil end
		return layers
	end
	return { {
		icon = "__reskins-angels__/graphics/icons/refining/numbers/num-" .. tier .. ".png",
		icon_size = 64, tint = tint, shift = { -13, 0 },
	} }
end
