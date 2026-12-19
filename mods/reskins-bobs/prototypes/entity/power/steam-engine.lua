-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.bobs and reskins.bobs.triggers.power.entities) then
	return
end
if not (reskins.bobs and reskins.bobs.triggers.power.steam) then
	return
end

-- Set input parameters
local inputs = {
	type = "generator",
	icon_name = "steam-engine",
	base_entity_name = "steam-engine",
	mod = "bobs",
	group = "power",
	particles = { ["medium"] = 2, ["big"] = 1 },
}

local tier_map = {
	["steam-engine"] = { tier = 1 },
	["bob-steam-engine-2"] = { tier = 2 },
	["bob-steam-engine-3"] = { tier = 3 },
	["bob-steam-engine-4"] = { tier = 4 },
	["bob-steam-engine-5"] = { tier = 5 },
}

---@param tint data.Color
---@return data.RotatedAnimation
local function get_steam_engine_remnant_animation(tint)
	---@type data.RotatedAnimation
	local remnant_animation = {
		layers = {
			-- Base
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/remnants/steam-engine-remnants-baked.png",
				width = 462,
				height = 386,
				direction_count = 4,
				shift = util.by_pixel(17, 6.5),
				scale = 0.5,
			},
			-- Color Mask
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/remnants/steam-engine-remnants-mask.png",
				blend_mode = "additive",
				width = 462,
				height = 386,
				direction_count = 4,
				shift = util.by_pixel(17, 6.5),
				tint = tint,
				scale = 0.5,
			},
		},
	}

	return remnant_animation
end

-- Reskin entities, create and assign extra details
for name, map in pairs(tier_map) do
	---@type data.GeneratorPrototype
	local entity = data.raw[inputs.type][name]
	if not entity then
		goto continue
	end
	inputs.tint = reskins.lib.tiers.get_tint(map.tier)

	reskins.lib.setup_standard_entity(name, map.tier, inputs)

	-- Fetch remnant
	local remnant = data.raw["corpse"][name .. "-remnants"]

	-- Reskin remnants
	local remnant_animation = get_steam_engine_remnant_animation(inputs.tint)
	remnant.animation = make_rotated_animation_variations_from_sheet(1, remnant_animation)

	-- Reskin entities
	entity.horizontal_animation = {
		layers = {
			-- Base
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-baked.png",
				width = 352,
				height = 257,
				frame_count = 32,
				line_length = 8,
				shift = util.by_pixel(1, -4.75),
				scale = 0.5,
			},
			-- Shared additive tier color; neutral light is baked into the base.
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-H-mask.png",
				width = 283,
				height = 99,
				frame_count = 1,
				line_length = 1,
				repeat_count = 32,
				shift = util.by_pixel(2.75, -28.75),
				tint = inputs.tint,
				blend_mode = "additive",
				scale = 0.5,
			},
			-- Shadow
			{
				filename = "__base__/graphics/entity/steam-engine/steam-engine-H-shadow.png",
				width = 508,
				height = 160,
				frame_count = 32,
				line_length = 8,
				draw_as_shadow = true,
				shift = util.by_pixel(48, 24),
				scale = 0.5,
			},
		},
	}

	if not mods["zzzparanoidal"] then
		local layers = entity.horizontal_animation.layers
		local still = layers[1]
		local motion = table.deepcopy(still)
		local prefix = still.filename:sub(1, -5) .. "-gfx-"
		still.filename, still.frame_count, still.line_length, still.repeat_count = prefix .. "static.png", 1, 1, 32
		motion.filename, motion.width, motion.height = prefix .. "animation.png", 221, 236
		motion.shift = util.by_pixel(2.25, -10)
		layers[1] = {layers = {still, motion}}
	end

	entity.vertical_animation = {
		layers = {
			-- Base
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-V-baked.png",
				width = 225,
				height = 391,
				frame_count = 32,
				line_length = 8,
				shift = util.by_pixel(4.75, -6.25),
				scale = 0.5,
			},
			-- Shared additive tier color; neutral light is baked into the base.
			{
				filename = "__reskins-bobs__/graphics/entity/power/steam-engine/steam-engine-V-mask.png",
				width = 87,
				height = 282,
				frame_count = 32,
				line_length = 8,
				shift = util.by_pixel(5.75, -22.5),
				tint = inputs.tint,
				blend_mode = "additive",
				scale = 0.5,
			},
			-- Shadow
			{
				filename = "__base__/graphics/entity/steam-engine/steam-engine-V-shadow.png",
				width = 330,
				height = 307,
				frame_count = 32,
				line_length = 8,
				draw_as_shadow = true,
				shift = util.by_pixel(40.5, 9.25),
				scale = 0.5,
			},
		},
	}

	-- Factorio 2.1: GeneratorPrototype::horizontal_animation/vertical_animation were moved to pictures (the old
	-- fields are silently ignored): east/west take the horizontal animation, north/south the vertical one.
	for direction, field in pairs({ north = "vertical_animation", east = "horizontal_animation", south = "vertical_animation", west = "horizontal_animation" }) do
		if entity[field] and not (entity.two_direction_only and (direction == "south" or direction == "west")) then
			entity.pictures = entity.pictures or {}
			entity.pictures[direction] = entity.pictures[direction] or {}
			entity.pictures[direction].animation = entity[field]
		end
	end
	entity.horizontal_animation, entity.vertical_animation = nil, nil

	::continue::
end
