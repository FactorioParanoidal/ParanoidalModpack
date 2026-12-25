-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.bobs and reskins.bobs.triggers.warfare.entities) then
	return
end

-- Set input parameters
local inputs = {
	type = "land-mine",
	mod = "bobs",
	group = "warfare",
	make_icons = false,
	make_explosions = false,
	make_remnants = false,
}

local tier_map = {
	"distractor-mine",
	"poison-mine",
	"slowdown-mine",
}

-- Reskin entities, create and assign extra details
for _, sprite in ipairs(tier_map) do
	local name = "bob-" .. sprite
	local path = "__reskins-bobs__/graphics/entity/warfare/" .. sprite .. "/" .. sprite
	---@type data.LandMinePrototype
	local entity = data.raw[inputs.type][name]
	if not entity then
		goto continue
	end

	reskins.lib.setup_standard_entity(name, 0, inputs)

	-- Reskin entities
	entity.picture_safe = {
		filename = path .. ".png",
		priority = "medium",
		width = 64,
		height = 64,
		scale = 0.5,
	}

	entity.picture_set = {
		filename = path .. "-set.png",
		priority = "medium",
		width = 64,
		height = 64,
		scale = 0.5,
	}

	::continue::
end
