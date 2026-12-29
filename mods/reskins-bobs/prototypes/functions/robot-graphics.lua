-- Copyright (c) 2024 Kirazy. See LICENSE.
-- Bob's two civilian robot families share the setup and the death sequence,
-- not the sheet rows. A missing row offset means the first row (no y field).
local robots = {}

local function layer(filename, rect, row)
	return {
		filename = filename, priority = "high", line_length = 16, direction_count = 16,
		width = rect[1], height = rect[2], shift = util.by_pixel(rect[3], rect[4]),
		y = row and row * rect[2], scale = 0.5,
	}
end

local function flight(stem, rect, tint, row)
	local base = layer(stem .. "-baked.png", rect, row)
	local mask = layer(stem .. "-mask.png", rect, row)
	mask.tint, mask.blend_mode = tint, "additive"
	return { layers = { base, mask } }
end

local function shadow(filename, rect, row)
	local sprite = layer(filename, rect, row)
	sprite.draw_as_shadow = true
	return sprite
end

local function remnant(stem, tint, width, x)
	return make_rotated_animation_variations_from_sheet(3, {
		layers = {
			{
				filename = stem .. "-baked.png", width = width, height = 114,
				direction_count = 1, shift = util.by_pixel(x, 1), scale = 0.5,
			},
			{
				filename = stem .. "-mask.png", width = width, height = 114,
				blend_mode = "additive", tint = tint,
				direction_count = 1, shift = util.by_pixel(x, 1), scale = 0.5,
			},
		},
	})
end

local construction = { 66, 76, 0, -4.5 }
local working = { 57, 74, -0.25, -5 }
local construction_shadow = { 104, 49, 33.5, 18.75 }
function robots.construction(entity, tint, stem, shade)
	entity.idle = flight(stem, construction, tint)
	entity.in_motion = flight(stem, construction, tint, 1)
	entity.working = flight(stem .. "-working", working, tint)
	for _, sprite in ipairs(entity.working.layers) do
		sprite.line_length, sprite.frame_count, sprite.animation_speed = 2, 2, 0.3
	end
	entity.shadow_idle = shadow(shade, construction_shadow)
	entity.shadow_in_motion = shadow(shade, construction_shadow)
	entity.shadow_working = shadow(shade, construction_shadow)
	entity.shadow_working.repeat_count = 2
end

local logistic = { 80, 84, 0, -3 }
local logistic_shadow = { 115, 57, 31.75, 19.75 }
function robots.logistic(entity, tint, stem, shade)
	-- Both sheets put the loaded variant ahead of the empty one.
	entity.idle = flight(stem, logistic, tint, 1)
	entity.idle_with_cargo = flight(stem, logistic, tint)
	entity.in_motion = flight(stem, logistic, tint, 3)
	entity.in_motion_with_cargo = flight(stem, logistic, tint, 2)
	entity.shadow_idle = shadow(shade, logistic_shadow, 1)
	entity.shadow_idle_with_cargo = shadow(shade, logistic_shadow)
	entity.shadow_in_motion = shadow(shade, logistic_shadow, 3)
	entity.shadow_in_motion_with_cargo = shadow(shade, logistic_shadow, 2)
end

function robots.apply(kind, tiers, paint, remnant_width, remnant_x)
	local inputs = {
		type = kind, icon_name = kind, base_entity_name = kind,
		mod = "bobs", group = "logistics", particles = { medium = 2 },
	}
	local path = "__reskins-bobs__/graphics/entity/logistics/" .. kind .. "/"
	local stem = path .. kind
	local shade = "__base__/graphics/entity/" .. kind .. "/" .. kind .. "-shadow.png"
	local remains = path .. "remnants/" .. kind .. "-remnants"
	for name, map in pairs(tiers) do
		local entity = data.raw[kind][name]
		if entity then
			local tier = reskins.lib.tiers.get_tier(map)
			if map.fusion_robot_color and reskins.lib.settings.get_value("reskins-bobs-do-progression-based-robots") then
				inputs.tint = map.fusion_robot_color
			else
				inputs.tint = reskins.lib.tiers.get_tint(tier)
			end
			reskins.lib.setup_standard_entity(name, tier, inputs)
			data.raw.corpse[name .. "-remnants"].animation = remnant(remains, inputs.tint, remnant_width, remnant_x)
			entity.corpse = nil -- Created by the dying particle on landing.
			paint(entity, inputs.tint, stem, shade)
			reskins.bobs.make_robot_particle(entity)
		end
	end
end

return robots
