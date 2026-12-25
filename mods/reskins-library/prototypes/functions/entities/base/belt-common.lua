-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Library. See LICENSE.md for license information.

local lib = reskins.lib
local util = require("util")
local prismatic = require("__reskins-library__.internal.prismatic-belts")
local profiles = {
	["transport-belt"] = {
		particles = { medium = 1, small = 2 }, width = 106, height = 102,
		directions = 4, x = 1, y = -0.5, variations = 2,
	},
	["underground-belt"] = {
		particles = { medium = 3, small = 2 }, width = 156, height = 144,
		directions = 8, x = 10.5, y = 3,
	},
	splitter = {
		particles = { medium = 1, big = 4 }, width = 190, height = 190,
		directions = 4, x = 3.5, y = 1.5,
	},
}

local function remnants(kind, profile, tint)
	local prefix = "__reskins-library__/graphics/entity/base/" .. kind .. "/remnants/" .. kind .. "-remnants-"
	local function layer(suffix)
		return {
			filename = prefix .. suffix .. ".png", width = profile.width, height = profile.height,
			direction_count = profile.directions, shift = util.by_pixel(profile.x, profile.y), scale = 0.5,
		}
	end
	local mask = layer("mask")
	mask.blend_mode, mask.tint = "additive", util.copy(tint)
	local animation = { layers = { layer("baked"), mask } }
	if profile.variations then return make_rotated_animation_variations_from_sheet(profile.variations, animation) end
	return animation
end

-- A label-only pass must not replace graphics, explosions or remnants.
return function(kind, name, tier, tint, labels, reskin, base)
	local entity = data.raw[kind][name]
	if not entity then return end
	local deferred = kind == "transport-belt" and prismatic(tier, name)
	if reskin == false then
		if labels and not deferred then lib.tiers.add_tier_labels_to_prototype_by_reference(tier, entity) end
		return
	end
	local profile = profiles[kind]
	tint = tint or lib.tiers.get_belt_tint(tier)
	lib.setup_standard_entity(name, tier, {
		type = kind, icon_name = kind, base_entity_name = base or kind,
		mod = "lib", group = "base", particles = profile.particles,
		tier_labels = labels or false, tint = tint, make_icons = not deferred,
	})
	-- Keep the linked corpse, explosion and tinted particles. Prismatic will
	-- supply the running sheet, item art and the final corpse animation.
	if deferred then return end
	data.raw.corpse[name .. "-remnants"].animation = remnants(kind, profile, tint)
	return entity, tint
end
