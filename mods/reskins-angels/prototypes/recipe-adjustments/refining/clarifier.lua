-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

local water_tint = util.color("#005799") -- Water void recipe tint for water
local mud_tint = util.color("#6a492c") -- AR:Angel's tint for mud

-- Both endpoints are named RGB values from util.color. Only the mixtures
-- have an explicit alpha; viscous mud uses the unchanged endpoint.
local function blend(weight)
	local water = 1 - weight
	return {
		r = mud_tint.r * weight + water_tint.r * water,
		g = mud_tint.g * weight + water_tint.g * water,
		b = mud_tint.b * weight + water_tint.b * water,
		a = 1,
	}
end

local fluids = {
	["angels-water-viscous-mud"] = mud_tint,
	["angels-water-heavy-mud"] = blend(0.8),
	["angels-water-concentrated-mud"] = blend(0.6),
	["angels-water-light-mud"] = blend(0.4),
	["angels-water-thin-mud"] = blend(0.2),
}

-- Revise fluid tints
for name, tint in pairs(fluids) do
	-- Set fluid tints
	local fluid = data.raw.fluid[name]
	if fluid then
		fluid.base_color = tint
		fluid.flow_color = { 0.7, 0.7, 0.7 }
	end
end

-- All main-category void recipes use the first ingredient's current color,
-- not just the mud recipes. Keep the reference to the fluid's base color.
for _, recipe in pairs(data.raw.recipe) do
	if recipe.categories and recipe.categories[1] == "angels-water-void" then
		local first = recipe.ingredients and recipe.ingredients[1]
		local fluid = first and data.raw.fluid[first.name]
		if fluid then recipe.crafting_machine_tint = { primary = fluid.base_color } end
	end
end
