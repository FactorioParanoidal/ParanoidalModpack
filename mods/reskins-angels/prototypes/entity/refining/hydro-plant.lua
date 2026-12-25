-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods
--
-- See LICENSE.md in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.angels and reskins.angels.triggers.refining.entities) then
	return
end

-- Set input parameters
local inputs = {
	type = "assembling-machine",
	icon_name = "hydro-plant",
	base_entity_name = "assembling-machine-1",
	mod = "angels",
	particles = { ["big"] = 1, ["medium"] = 2 },
	group = "refining",
	make_remnants = false,
}

local tier_map = {
	["angels-hydro-plant"] = { tier = 1 },
	["angels-hydro-plant-2"] = { tier = 2 },
	["angels-hydro-plant-3"] = { tier = 3 },
	["angels-hydro-plant-4"] = { tier = 4 }, -- Extended Angels
}

-- Keep the two original anchors and playback conditions, but draw one strip per bank.
local function combine_rows(graphics)
	local visuals = graphics.working_visualisations
	local function bank(index, file, width, height, dy)
		local animation = table.deepcopy(visuals[index].animation.layers[1])
		animation.filename = "__reskins-angels__/graphics/entity/refining/hydro-plant/" .. file
		animation.width, animation.height = width, height
		animation.shift = util.by_pixel(0, dy)
		visuals[index].animation = animation
	end
	bank(1, "fan-row.png", 107, 269, 0)
	bank(2, "dynamo-row.png", 41, 228, 0.25)
end

-- Reskin entities, create and assign extra details
for name, map in pairs(tier_map) do
	---@type data.AssemblingMachinePrototype
	local entity = data.raw[inputs.type][name]
	if not entity then
		goto continue
	end

	local tier = reskins.lib.tiers.get_tier(map)
	inputs.tint = map.tint or reskins.lib.tiers.get_tint(tier)

	reskins.lib.setup_standard_entity(name, tier, inputs)

	-- Reskin entities
	combine_rows(entity.graphics_set)
	combine_rows(entity.graphics_set_flipped)
	entity.graphics_set.animation = {
		layers = {
			-- Base
			{
				filename = "__reskins-angels__/graphics/entity/refining/hydro-plant/hydro-plant-base-baked.png",
				priority = "extra-high",
				width = 459,
				height = 491,
				shift = util.by_pixel(0, 0),
				scale = 0.5,
			},
			-- Mask
			{
				filename = "__reskins-angels__/graphics/entity/refining/hydro-plant/hydro-plant-mask.png",
				priority = "extra-high",
				width = 459,
				height = 491,
				shift = util.by_pixel(0, 0),
				tint = inputs.tint,
				blend_mode = "additive",
				scale = 0.5,
			},
		},
	}
	entity.graphics_set_flipped.animation = {
		layers = {
			-- Base
			{
				filename = "__reskins-angels__/graphics/entity/refining/hydro-plant/hydro-plant-base-baked.png",
				priority = "extra-high",
				width = 459,
				height = 491,
				shift = util.by_pixel(0, 0),
				scale = 0.5,
			},
			-- Mask
			{
				filename = "__reskins-angels__/graphics/entity/refining/hydro-plant/hydro-plant-mask.png",
				priority = "extra-high",
				width = 459,
				height = 491,
				shift = util.by_pixel(0, 0),
				tint = inputs.tint,
				blend_mode = "additive",
				scale = 0.5,
			},
		},
	}

	::continue::
end
