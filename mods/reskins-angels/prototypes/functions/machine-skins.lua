-- Copyright (c) 2024 Kirazy
-- Part of Artisanal Reskins: Angel's Mods. See LICENSE.md for license information.

-- Only machines with a single animated body, additive mask and optional shadow.
-- Leave the body intact here: the standalone or pack pass splits it after copies.
local sheets = require("__reskins-angels__/machine-sheets")

return function(skin, tier_map)
	local inputs = {
		type = "assembling-machine", icon_name = skin.name, group = skin.group,
		base_entity_name = "assembling-machine-1", mod = "angels",
		particles = { big = 1, medium = 2 }, make_remnants = false,
	}
	local folder = "__reskins-angels__/graphics/entity/" .. skin.group .. "/" .. skin.name .. "/"
	local body = folder .. (skin.body or skin.name .. "-baked") .. ".png"
	local mask = folder .. skin.name .. "-mask.png"
	local width, height, count, columns = table.unpack(assert(sheets[body], body), 1, 4)
	local shadow = skin.shadow
	local shadow_file = shadow and "__angelssmeltinggraphics__/graphics/entity/" .. skin.name .. "/" .. skin.name .. "-shadow.png"

	-- A still mask or shadow repeats one frame; animated shadows have their own grid.
	local function layer(file, w, h, line_length, x, y)
		return {
			filename = file, priority = "extra-high", width = w, height = h,
			line_length = line_length, frame_count = line_length and count,
			repeat_count = not line_length and count or nil,
			shift = x and util.by_pixel(x, y) or { 0, 0 },
			animation_speed = skin.speed, scale = skin.scale,
		}
	end

	for name, map in pairs(tier_map) do
		local entity = data.raw[inputs.type][name]
		if entity then
			local tier = reskins.lib.tiers.get_tier(map)
			inputs.tint = map.tint or reskins.lib.tiers.get_tint(tier)
			reskins.lib.setup_standard_entity(name, tier, inputs)

			local layers = {
				layer(body, width, height, columns, skin.x, skin.y),
				layer(mask, width, height, skin.animated_mask and columns, skin.x, skin.y),
			}
			layers[2].tint, layers[2].blend_mode = inputs.tint, "additive"
			if shadow then
				layers[3] = layer(shadow_file, shadow.width, shadow.height, shadow.columns, shadow.x, shadow.y)
				layers[3].draw_as_shadow = true
			end
			entity.graphics_set.animation = { layers = layers }
		end
	end
end
