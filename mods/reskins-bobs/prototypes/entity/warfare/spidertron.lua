-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Bob's Mods
--
-- See LICENSE in the project directory for license information.

-- Check to see if reskinning needs to be done.
if not (reskins.bobs and reskins.bobs.triggers.warfare.entities) then
	return
end

local spidertrons = {
	"bob-antron",
	"bob-tankotron",
	"bob-logistic-spidertron",
	"bob-heavy-spidertron",
}

local function do_spidertron_icons(name)
	local item_with_entity_data = data.raw["item-with-entity-data"][name]
	if not item_with_entity_data then
		return
	end

	---@type DeferrableIconData
	local deferrable_icon = {
		name = name,
		type_name = "spider-vehicle",
		icon_data = { {
			icon = "__reskins-bobs__/graphics/icons/warfare/spidertron/" .. name .. ".png",
			icon_size = 64,
			scale = 0.5,
		} },
	}

	reskins.lib.icons.assign_deferrable_icon(deferrable_icon)

	-- These are single 64px icons. The mask requires icon_tintable itself in 2.1.
	local path = "__reskins-bobs__/graphics/icons/warfare/spidertron/" .. name
	item_with_entity_data.icon_tintables, item_with_entity_data.icon_tintable_masks = nil, nil
	item_with_entity_data.icon_tintable = path .. "-tintable.png"
	item_with_entity_data.icon_tintable_size = 64
	item_with_entity_data.icon_tintable_mask = path .. "-tintable-mask.png"
	item_with_entity_data.icon_tintable_mask_size = 64
end

for _, name in pairs(spidertrons) do
	do_spidertron_icons(name)
end

-- Add a tank cannon to the Tankotron
local tankotron = data.raw["spider-vehicle"]["bob-tankotron"]
if tankotron then
	table.insert(tankotron.graphics_set.animation.layers, 1, {
		filename = "__base__/graphics/entity/tank/tank-turret-mask.png",
		width = 72,
		height = 66,
		line_length = 8,
		direction_count = 64,
		scale = 0.5,
		apply_runtime_tint = true,
		shift = util.by_pixel(0, -10),
	})

	table.insert(tankotron.graphics_set.animation.layers, 1, {
		filename = "__base__/graphics/entity/tank/tank-turret.png",
		width = 179,
		height = 132,
		line_length = 8,
		direction_count = 64,
		scale = 0.5,
		shift = util.by_pixel(0, -9),
	})
end

-- Revise projectile locations for the various spidertrons
local guns = {
	["bob-spidertron-gatling-gun"] = {
		projectile_center = { 0, 2.3 },
		projectile_creation_distance = 1.5,
		projectile_orientation_offset = 1,
	},
	["bob-spidertron-cannon-1"] = {
		projectile_center = { 0.3, 2 },
		projectile_creation_distance = 1.65,
		projectile_orientation_offset = 0, -- -1.65
	},
	["bob-spidertron-cannon-2"] = {
		projectile_center = { -0.3, 2 },
		projectile_creation_distance = 1.65, -- 1.65
		projectile_orientation_offset = 0, -- -1.65
	},
}

for gun, attack_parameters in pairs(guns) do
	local spidertron_gun = data.raw["gun"][gun]
	if spidertron_gun then
		spidertron_gun.attack_parameters = util.merge({ spidertron_gun.attack_parameters, attack_parameters })
	end
end

-- Beam weapon projectile centers cannot be adjusted on player/unit prototypes, unfortunately.
-- See https://forums.factorio.com/viewtopic.php?f=28&t=100458&p=555629&hilit=source_offset#p555629
